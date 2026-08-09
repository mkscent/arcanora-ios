//
//  InsightOrchestratorTests.swift
//  ArcanoraTests
//
//  Covers implementation file 15's Core-Data-facing requirements: file 14's seeded
//  ("Read with this card") readings are excluded from card-derived statistics, every
//  computation is persisted as an auditable `InsightRun`, and the monthly reflection
//  pipeline's aggregate never carries raw journal text into the one function that calls
//  the AI gateway.
//

import CoreData
import XCTest
@testable import Arcanora

private final class CapturingReflectionGatewayClient: MonthlyReflectionGatewayClient {
    private(set) var receivedAggregate: MonthlyReflectionAggregate?

    func generateReflectionEssay(aggregate: MonthlyReflectionAggregate) async throws -> String {
        receivedAggregate = aggregate
        return "A generated essay."
    }
}

@MainActor
final class InsightOrchestratorTests: XCTestCase {
    private var controller: PersistenceController!
    private var context: NSManagedObjectContext!
    private var contentRepository: ContentRepository!
    private var readingRepository: ReadingRepository!
    private var journalRepository: JournalRepository!
    private var insightRepository: InsightRepository!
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
        insightRepository = CoreDataInsightRepository(context: context)

        deck = try XCTUnwrap(contentRepository.defaultDeck())
        oneCardSpread = try XCTUnwrap(contentRepository.spread(slug: "one-card"))
    }

    private func card(slug: String) throws -> Card {
        try XCTUnwrap(try contentRepository.card(slug: slug))
    }

    @discardableResult
    private func makeReading(cardSlug: String = "the-fool", category: String? = nil) throws -> Reading {
        try readingRepository.createReading(
            spread: oneCardSpread, deck: deck, question: nil, category: category,
            isDailyCard: false, readingLocalDate: nil, reversalsEnabled: true,
            drawnCards: [DrawnCard(card: try card(slug: cardSlug), positionIndex: 0, positionLabel: "Your question", isReversed: false)]
        )
    }

    /// `Reading` is immutable after its first save (§8.1) — `drawnAt` can't be backdated
    /// via a second update the way `JournalEntry.createdAt` can below, so a
    /// month-in-the-past reading has to be built directly, setting every field before the
    /// first (and only) save, mirroring the pattern file 08's tests already established
    /// for this exact constraint.
    @discardableResult
    private func makeReading(cardSlug: String = "the-fool", category: String? = nil, drawnAt: Date) throws -> Reading {
        let reading = Reading(context: context)
        reading.id = UUID()
        reading.sequenceNumber = try readingRepository.nextSequenceNumber()
        reading.spread = oneCardSpread
        reading.spreadNameSnapshot = oneCardSpread.name
        reading.deck = deck
        reading.category = category
        reading.isDailyCard = false
        reading.isSeededCard = false
        reading.reversalsEnabledSnapshot = true
        reading.drawnAt = drawnAt
        reading.createdAt = drawnAt
        reading.modifiedAt = drawnAt
        reading.completedAt = drawnAt

        let readingCard = ReadingCard(context: context)
        readingCard.id = UUID()
        readingCard.reading = reading
        readingCard.card = try card(slug: cardSlug)
        readingCard.positionIndex = 0
        readingCard.positionLabel = "Your question"
        readingCard.isReversed = false
        readingCard.drawnAt = drawnAt
        readingCard.createdAt = drawnAt
        readingCard.modifiedAt = drawnAt

        try context.save()
        return reading
    }

    // MARK: - Seeded-card exclusion (file 14 ⇄ file 15)

    func testSeededReadingsAreExcludedFromCardSampleBuilding() throws {
        let drawEngine = DrawEngine(readingRepository: readingRepository, preferencesRepository: CoreDataPreferencesRepository(context: context, userRepository: CoreDataUserRepository(context: context)))
        try drawEngine.drawSeeded(card: try card(slug: "the-magician"), spread: oneCardSpread, deck: deck, question: nil, category: nil)
        try makeReading(cardSlug: "the-fool")

        let readings = try readingRepository.readingsForAnalysis()
        let samples = InsightSampleBuilder.cardSamples(from: readings)

        XCTAssertEqual(samples.count, 1)
        XCTAssertEqual(samples.first?.cardSlug, "the-fool")
        XCTAssertFalse(samples.contains { $0.cardSlug == "the-magician" }, "a seeded draw must never enter the statistics sample")
    }

    // MARK: - InsightRun persistence (§11.2 auditability)

    func testRunAndPersistRecordsAnInsightRunEvenWhenBelowTheReadingFloor() throws {
        try makeReading()

        let orchestrator = InsightOrchestrator(readingRepository: readingRepository, journalRepository: journalRepository, insightRepository: insightRepository)
        let result = try orchestrator.runAndPersist()

        guard case .notEnoughData(let count) = result else {
            return XCTFail("expected .notEnoughData, got \(result)")
        }
        XCTAssertEqual(count, 1)

        let run = try XCTUnwrap(try insightRepository.latestRun())
        XCTAssertEqual(run.readingCountAtRun, 1)
        XCTAssertEqual(run.engineVersion, InsightEngine.engineVersion)
    }

    func testRunAndPersistRecordsEveryCandidateNotJustTheSurfacedOne() throws {
        // Force a clear signal: every reading draws a Cups card.
        for index in 0..<40 {
            try makeReading(cardSlug: index % 2 == 0 ? "the-fool" : "the-magician")
        }
        for _ in 0..<40 {
            try makeReading(cardSlug: "ace-of-cups")
        }

        let orchestrator = InsightOrchestrator(readingRepository: readingRepository, journalRepository: journalRepository, insightRepository: insightRepository)
        let result = try orchestrator.runAndPersist()

        guard case .insight = result else {
            return XCTFail("expected a surfaced insight given a strongly skewed sample, got \(result)")
        }
        let surfaced = try XCTUnwrap(try insightRepository.surfacedInsight())
        XCTAssertTrue(surfaced.isSurfaced)

        let run = try XCTUnwrap(try insightRepository.latestRun())
        let allInsights = (run.insights as? Set<Insight>) ?? []
        XCTAssertGreaterThan(allInsights.count, 1, "every candidate considered must be recorded, not only the one that surfaced — that's what makes a later audit possible")
    }

    // MARK: - Monthly reflection data minimization (§10.4)

    func testMonthlyReflectionNeverSendsRawJournalTextToTheGateway() async throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let now = Date()
        guard let priorMonthDate = calendar.date(byAdding: .month, value: -1, to: now) else {
            return XCTFail("could not compute a prior-month date")
        }

        let secretPhrase = "zzz-unique-private-secret-phrase-123"
        for _ in 0..<8 {
            try makeReading(category: "Love", drawnAt: priorMonthDate)
        }

        let entry = try journalRepository.createEntry(reading: nil, note: secretPhrase, mood: nil, tags: [])
        entry.setValue(priorMonthDate, forKey: "createdAt")
        try context.save()

        let gatewayClient = CapturingReflectionGatewayClient()
        let readings = try readingRepository.readingsForAnalysis()
        let entries = try journalRepository.entries(includeArchived: true, includeDeleted: false)

        _ = try await MonthlyReflectionPipeline.generateReflection(
            readings: readings, journalEntries: entries, gatewayClient: gatewayClient, referenceDate: now
        )

        let aggregate = try XCTUnwrap(gatewayClient.receivedAggregate)
        XCTAssertEqual(aggregate.readingCount, 8)

        // Exhaustively check every string surface the aggregate exposes.
        let allStrings = [aggregate.dominantCategory].compactMap { $0 } + aggregate.moodArc + aggregate.recurringJournalThemes
        XCTAssertFalse(allStrings.contains(secretPhrase), "raw journal text must never reach the aggregate sent to the AI gateway")
        for value in allStrings {
            XCTAssertFalse(value.contains(secretPhrase))
        }
    }

    func testMonthlyReflectionReturnsInsufficientDataBelowEightReadings() async throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let now = Date()
        let priorMonthDate = try XCTUnwrap(calendar.date(byAdding: .month, value: -1, to: now))

        for _ in 0..<5 {
            try makeReading(drawnAt: priorMonthDate)
        }

        let gatewayClient = CapturingReflectionGatewayClient()
        let readings = try readingRepository.readingsForAnalysis()

        do {
            _ = try await MonthlyReflectionPipeline.generateReflection(
                readings: readings, journalEntries: [], gatewayClient: gatewayClient, referenceDate: now
            )
            XCTFail("expected insufficientData to be thrown")
        } catch MonthlyReflectionError.insufficientData {
            // expected
        }
        XCTAssertNil(gatewayClient.receivedAggregate, "the gateway must never be called below the 8-reading floor")
    }
}
