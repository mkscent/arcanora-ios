//
//  AIContextBuilderTests.swift
//  ArcanoraTests
//
//  Covers implementation file 08's explicit acceptance criteria: the consent boundary
//  (no journal/history content leaves the device when declined, even if gating would
//  otherwise include it), the <5-prior-readings history gate, the standing history
//  disclosure instruction, payload token budgeting, and prefix-cache byte-identity of the
//  System + Card reference layers.
//

import CoreData
import XCTest
@testable import Arcanora

@MainActor
final class AIContextBuilderTests: XCTestCase {
    private var controller: PersistenceController!
    private var context: NSManagedObjectContext!
    private var contentRepository: ContentRepository!
    private var readingRepository: ReadingRepository!
    private var journalRepository: JournalRepository!
    private var profileRepository: ProfileRepository!
    private var preferencesRepository: PreferencesRepository!
    private var deck: Deck!
    private var oneCardSpread: Spread!

    override func setUpWithError() throws {
        controller = .inMemory
        context = controller.container.viewContext
        UserDefaults.standard.removeObject(forKey: "arcanora.content.loadedContentVersion")
        try ContentLoader(context: context).loadBundledContentIfNeeded()

        contentRepository = CoreDataContentRepository(context: context)
        readingRepository = CoreDataReadingRepository(context: context)
        journalRepository = CoreDataJournalRepository(context: context)
        let userRepository = CoreDataUserRepository(context: context)
        profileRepository = CoreDataProfileRepository(context: context, userRepository: userRepository)
        preferencesRepository = CoreDataPreferencesRepository(context: context, userRepository: userRepository)

        deck = try XCTUnwrap(contentRepository.defaultDeck())
        oneCardSpread = try XCTUnwrap(contentRepository.spread(slug: "one-card"))
    }

    private func makeBuilder(clock: @escaping () -> Date = Date.init) -> AIContextBuilder {
        AIContextBuilder(
            readingRepository: readingRepository,
            journalRepository: journalRepository,
            profileRepository: profileRepository,
            preferencesRepository: preferencesRepository,
            contentRepository: contentRepository,
            deck: deck,
            clock: clock
        )
    }

    /// Bypasses `DrawEngine`/the repository's real-`Date()` timestamps so tests can place
    /// readings at controlled points in the past — the repository itself has no injectable
    /// clock (by design, for real draws), but a fresh, not-yet-saved `Reading` can still
    /// have any field set before its first save.
    @discardableResult
    private func makeReading(
        sequenceNumber: Int64,
        cardSlug: String,
        category: String?,
        question: String? = nil,
        drawnAt: Date
    ) throws -> Reading {
        let cardRequest = Card.fetchRequest()
        cardRequest.predicate = NSPredicate(format: "slug == %@", cardSlug)
        cardRequest.fetchLimit = 1
        let card = try XCTUnwrap(context.fetch(cardRequest).first)

        let reading = Reading(context: context)
        reading.id = UUID()
        reading.sequenceNumber = sequenceNumber
        reading.spread = oneCardSpread
        reading.spreadNameSnapshot = oneCardSpread.name
        reading.deck = deck
        reading.question = question
        reading.category = category
        reading.isDailyCard = false
        reading.reversalsEnabledSnapshot = true
        reading.drawnAt = drawnAt
        reading.createdAt = drawnAt
        reading.modifiedAt = drawnAt
        reading.completedAt = drawnAt

        let readingCard = ReadingCard(context: context)
        readingCard.id = UUID()
        readingCard.reading = reading
        readingCard.card = card
        readingCard.positionIndex = 0
        readingCard.positionLabel = "Your question"
        readingCard.isReversed = false
        readingCard.drawnAt = drawnAt
        readingCard.createdAt = drawnAt
        readingCard.modifiedAt = drawnAt

        try context.save()
        return reading
    }

    private func daysAgo(_ days: Int, from now: Date) -> Date {
        now.addingTimeInterval(-Double(days) * 24 * 60 * 60)
    }

    // MARK: - Consent boundary (§17.1, §9.2)

    func testConsentDeclinedOmitsHistoryAndJournalEvenWhenGatingWouldInclude() async throws {
        let now = Date()
        try preferencesRepository.setAIHistoryConsent(false)
        try preferencesRepository.setAIJournalConsent(false)

        // 5 prior readings sharing a category with the current one — gating alone would
        // include History; consent must still block it.
        for index in 0..<5 {
            try makeReading(sequenceNumber: Int64(index + 1), cardSlug: "the-fool", category: "Love", drawnAt: daysAgo(10, from: now))
        }
        try journalRepository.createEntry(reading: nil, note: "A private reflection about love.", mood: nil, tags: [])

        let current = try makeReading(sequenceNumber: 6, cardSlug: "the-fool", category: "Love", drawnAt: now)

        let payload = await makeBuilder(clock: { now }).buildInterpretationPayload(for: current)

        XCTAssertNil(payload.history)
        XCTAssertNil(payload.journal)
        XCTAssertFalse(payload.serialized.contains("private reflection"), "no journal content may leave the device without consent")
    }

    func testConsentGrantedIncludesHistoryWhenGatingPasses() async throws {
        let now = Date()
        try preferencesRepository.setAIHistoryConsent(true)
        try preferencesRepository.setAIJournalConsent(true)

        for index in 0..<5 {
            try makeReading(sequenceNumber: Int64(index + 1), cardSlug: "the-fool", category: "Love", drawnAt: daysAgo(10, from: now))
        }
        let current = try makeReading(sequenceNumber: 6, cardSlug: "the-fool", category: "Love", drawnAt: now)

        let payload = await makeBuilder(clock: { now }).buildInterpretationPayload(for: current)

        XCTAssertNotNil(payload.history, "5 prior readings with matching card + category should clear the gate")
    }

    func testHistoryAndJournalConsentAreFullyIndependentInEitherDirection() async throws {
        let now = Date()
        try preferencesRepository.setAIHistoryConsent(true)
        try preferencesRepository.setAIJournalConsent(false)

        var priorReading: Reading?
        for index in 0..<5 {
            priorReading = try makeReading(sequenceNumber: Int64(index + 1), cardSlug: "the-fool", category: "Love", drawnAt: daysAgo(10, from: now))
        }
        // Linked to a same-category, same-card prior reading so journal gating (matched
        // independently of history gating, in `RelevanceRetriever.relevantJournalExcerpts`)
        // actually clears — an unlinked entry would never pass regardless of consent.
        try journalRepository.createEntry(reading: priorReading, note: "A private reflection about love.", mood: nil, tags: [])
        let current = try makeReading(sequenceNumber: 6, cardSlug: "the-fool", category: "Love", drawnAt: now)

        let historyGrantedPayload = await makeBuilder(clock: { now }).buildInterpretationPayload(for: current)
        XCTAssertNotNil(historyGrantedPayload.history, "granting history consent must not depend on journal consent")
        XCTAssertNil(historyGrantedPayload.journal, "declining journal consent must hold even though history is granted")

        try preferencesRepository.setAIHistoryConsent(false)
        try preferencesRepository.setAIJournalConsent(true)

        let journalGrantedPayload = await makeBuilder(clock: { now }).buildInterpretationPayload(for: current)
        XCTAssertNil(journalGrantedPayload.history, "declining history consent must hold even though journal is granted")
        XCTAssertNotNil(journalGrantedPayload.journal, "granting journal consent must not depend on history consent")
    }

    // MARK: - History gating (§9.2)

    func testFewerThanFivePriorReadingsOmitsHistoryEntirely() async throws {
        let now = Date()
        try preferencesRepository.setAIHistoryConsent(true)
        try preferencesRepository.setAIJournalConsent(true)

        for index in 0..<4 {
            try makeReading(sequenceNumber: Int64(index + 1), cardSlug: "the-fool", category: "Love", drawnAt: daysAgo(10, from: now))
        }
        let current = try makeReading(sequenceNumber: 5, cardSlug: "the-fool", category: "Love", drawnAt: now)

        let payload = await makeBuilder(clock: { now }).buildInterpretationPayload(for: current)

        XCTAssertNil(payload.history, "4 prior readings must not clear the ≥5 threshold — omitted entirely, not partially populated")
    }

    func testReadingsOlderThanNinetyDaysAreExcludedFromHistory() async throws {
        let now = Date()
        try preferencesRepository.setAIHistoryConsent(true)
        try preferencesRepository.setAIJournalConsent(true)

        // 5 prior readings that clear the count threshold, but all too old to be relevant.
        for index in 0..<5 {
            try makeReading(sequenceNumber: Int64(index + 1), cardSlug: "the-fool", category: "Love", drawnAt: daysAgo(120, from: now))
        }
        let current = try makeReading(sequenceNumber: 6, cardSlug: "the-fool", category: "Love", drawnAt: now)

        let payload = await makeBuilder(clock: { now }).buildInterpretationPayload(for: current)

        XCTAssertNil(payload.history, "a relevant card/category match older than 90 days must not be surfaced")
    }

    // MARK: - Standing history-disclosure instruction (step 3)

    func testSystemLayerAlwaysContainsTheHistoryDisclosureInstruction() async throws {
        let now = Date()
        try preferencesRepository.setAIHistoryConsent(true)
        try preferencesRepository.setAIJournalConsent(true)
        let noHistoryReading = try makeReading(sequenceNumber: 1, cardSlug: "the-fool", category: "Love", drawnAt: now)

        let payloadWithoutHistory = await makeBuilder(clock: { now }).buildInterpretationPayload(for: noHistoryReading)
        XCTAssertNil(payloadWithoutHistory.history)
        XCTAssertTrue(
            payloadWithoutHistory.system.localizedCaseInsensitiveContains("reference it explicitly"),
            "the instruction must be a standing part of System, not appended only when history exists"
        )

        for index in 0..<5 {
            try makeReading(sequenceNumber: Int64(index + 2), cardSlug: "the-fool", category: "Love", drawnAt: daysAgo(10, from: now))
        }
        let withHistoryReading = try makeReading(sequenceNumber: 7, cardSlug: "the-fool", category: "Love", drawnAt: now)
        let payloadWithHistory = await makeBuilder(clock: { now }).buildInterpretationPayload(for: withHistoryReading)

        XCTAssertNotNil(payloadWithHistory.history)
        XCTAssertEqual(
            payloadWithHistory.system, payloadWithoutHistory.system,
            "System is static — identical whether or not history ends up included"
        )
    }

    // MARK: - Prefix-cache byte-identity (§9.2)

    func testSystemAndCardReferenceAreByteIdenticalRegardlessOfQuestionOrHistory() async throws {
        let now = Date()
        try preferencesRepository.setAIHistoryConsent(true)
        try preferencesRepository.setAIJournalConsent(true)

        let readingA = try makeReading(sequenceNumber: 1, cardSlug: "the-fool", category: "Love", question: "What should I focus on?", drawnAt: now)
        let readingB = try makeReading(sequenceNumber: 2, cardSlug: "the-fool", category: "Career", question: nil, drawnAt: now)

        let builder = makeBuilder(clock: { now })
        let payloadA = await builder.buildInterpretationPayload(for: readingA)
        let payloadB = await builder.buildInterpretationPayload(for: readingB)

        XCTAssertEqual(payloadA.system, payloadB.system)
        XCTAssertEqual(payloadA.cardReference, payloadB.cardReference, "same drawn card ⇒ identical Card reference layer regardless of question/category")
        XCTAssertNotEqual(payloadA.reading, payloadB.reading, "the Reading layer itself does vary with the question/category")
    }

    // MARK: - Token budgeting (§13.4)

    func testTypicalPayloadProducesAPositiveReasonableTokenEstimate() async throws {
        let now = Date()
        let reading = try makeReading(sequenceNumber: 1, cardSlug: "the-fool", category: "Love", question: "What should I focus on?", drawnAt: now)

        let payload = await makeBuilder(clock: { now }).buildInterpretationPayload(for: reading)

        // Placeholder card-meaning content (file 02) is intentionally shorter than real
        // authored copy will be, so this only asserts the estimate is sane — hitting the
        // real 1,500–3,000 budget is explicitly a post-launch validation task against real
        // traffic and real content (§13.4), not something this file can prove today.
        XCTAssertGreaterThan(payload.estimatedTokenCount, 0)
        XCTAssertLessThan(payload.estimatedTokenCount, 3_000)
    }

    func testOversizedPayloadIsDetectedByTheBudgetThreshold() {
        let hugeLayer = String(repeating: "word ", count: 5_000) // ~25,000 characters
        let payload = AIRequestPayload(
            system: AIContextBuilder.systemLayer,
            cardReference: hugeLayer,
            reading: "Reading:",
            userProfile: "User profile:",
            history: nil,
            journal: nil
        )
        XCTAssertGreaterThan(payload.estimatedTokenCount, 3_000, "the size check must be able to catch an oversized payload")
    }

    // MARK: - Relevance retrieval ranking (RelevanceRetriever, exercised directly)

    func testRelevanceRetrieverRanksCardOverlapAboveCategoryOnlyMatch() throws {
        let now = Date()
        let retriever = RelevanceRetriever(readingRepository: readingRepository, journalRepository: journalRepository, clock: { now })

        // 5 filler readings to clear the count threshold, unrelated card/category.
        for index in 0..<5 {
            try makeReading(sequenceNumber: Int64(index + 1), cardSlug: "the-magician", category: "General guidance", drawnAt: daysAgo(5, from: now))
        }
        // Category-only match.
        let categoryOnly = try makeReading(sequenceNumber: 10, cardSlug: "the-star", category: "Love", drawnAt: daysAgo(4, from: now))
        // Card-overlap match (same card as the current reading).
        let cardOverlap = try makeReading(sequenceNumber: 11, cardSlug: "the-fool", category: "Career", drawnAt: daysAgo(3, from: now))

        let current = try makeReading(sequenceNumber: 12, cardSlug: "the-fool", category: "Love", drawnAt: now)

        let results = try retriever.relevantPriorReadings(for: current)

        XCTAssertTrue(results.contains { $0.id == cardOverlap.id })
        XCTAssertTrue(results.contains { $0.id == categoryOnly.id })
        XCTAssertEqual(results.first?.id, cardOverlap.id, "card overlap is the stronger signal and must rank first")
    }
}
