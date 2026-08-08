//
//  JournalRepositoryTests.swift
//  ArcanoraTests
//
//  Covers implementation file 13's data-layer requirements: search across notes,
//  questions, card names, and tags (§21.3), the 1,000-entry <200ms search performance
//  budget (step 5), favourites/mood/card/date filters, curated mood seeding, tag
//  find-or-create, and the soft-delete/purge distinction (step 10) — "marked deleted" and
//  "purged" are asserted as two different, separately-testable moments.
//

import CoreData
import XCTest
@testable import Arcanora

final class JournalRepositoryTests: XCTestCase {
    private var controller: PersistenceController!
    private var context: NSManagedObjectContext!
    private var contentRepository: ContentRepository!
    private var readingRepository: ReadingRepository!
    private var journalRepository: JournalRepository!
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

        deck = try XCTUnwrap(contentRepository.defaultDeck())
        oneCardSpread = try XCTUnwrap(contentRepository.spread(slug: "one-card"))
    }

    private func makeReading(question: String? = nil, cardSlug: String = "the-fool") throws -> Reading {
        let cardRequest = Card.fetchRequest()
        cardRequest.predicate = NSPredicate(format: "slug == %@", cardSlug)
        cardRequest.fetchLimit = 1
        let card = try XCTUnwrap(context.fetch(cardRequest).first)

        return try readingRepository.createReading(
            spread: oneCardSpread, deck: deck, question: question, category: nil,
            isDailyCard: false, readingLocalDate: nil, reversalsEnabled: true,
            drawnCards: [DrawnCard(card: card, positionIndex: 0, positionLabel: "Your question", isReversed: false)]
        )
    }

    // MARK: - Search across notes/questions/card names/tags

    func testSearchMatchesNoteText() throws {
        let reading = try makeReading()
        try journalRepository.createEntry(reading: reading, note: "A quiet morning of clarity.", mood: nil, tags: [])

        let results = try journalRepository.searchEntries(JournalSearchFilter(query: "clarity"))
        XCTAssertEqual(results.count, 1)
    }

    func testSearchMatchesReadingQuestion() throws {
        let reading = try makeReading(question: "Should I take the new job?")
        try journalRepository.createEntry(reading: reading, note: nil, mood: nil, tags: [])

        let results = try journalRepository.searchEntries(JournalSearchFilter(query: "new job"))
        XCTAssertEqual(results.count, 1)
    }

    func testSearchMatchesCardName() throws {
        let reading = try makeReading(cardSlug: "the-magician")
        try journalRepository.createEntry(reading: reading, note: nil, mood: nil, tags: [])

        let results = try journalRepository.searchEntries(JournalSearchFilter(query: "Magician"))
        XCTAssertEqual(results.count, 1)
    }

    func testSearchMatchesTagLabel() throws {
        let reading = try makeReading()
        let tag = try journalRepository.findOrCreateTag(label: "career")
        try journalRepository.createEntry(reading: reading, note: nil, mood: nil, tags: [tag])

        let results = try journalRepository.searchEntries(JournalSearchFilter(query: "career"))
        XCTAssertEqual(results.count, 1)
    }

    func testSearchExcludesNonMatchingEntries() throws {
        let reading = try makeReading()
        try journalRepository.createEntry(reading: reading, note: "Nothing relevant here.", mood: nil, tags: [])

        let results = try journalRepository.searchEntries(JournalSearchFilter(query: "unrelated-term-xyz"))
        XCTAssertTrue(results.isEmpty)
    }

    // MARK: - Filters

    func testFavouritesOnlyFilterExcludesNonFavourites() throws {
        let readingA = try makeReading()
        let entryA = try journalRepository.createEntry(reading: readingA, note: "A", mood: nil, tags: [])
        let readingB = try makeReading()
        try journalRepository.createEntry(reading: readingB, note: "B", mood: nil, tags: [])

        try journalRepository.setFavourite(entryID: try XCTUnwrap(entryA.id), isFavourite: true)

        let results = try journalRepository.searchEntries(JournalSearchFilter(favouritesOnly: true))
        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results.first?.id, entryA.id)
    }

    func testMoodFilterMatchesOnlyThatMood() throws {
        let moods = try journalRepository.availableMoods()
        let hopeful = try XCTUnwrap(moods.first { $0.label == "Hopeful" })
        let anxious = try XCTUnwrap(moods.first { $0.label == "Anxious" })

        let readingA = try makeReading()
        try journalRepository.createEntry(reading: readingA, note: nil, mood: hopeful, tags: [])
        let readingB = try makeReading()
        try journalRepository.createEntry(reading: readingB, note: nil, mood: anxious, tags: [])

        let results = try journalRepository.searchEntries(JournalSearchFilter(moodID: hopeful.id))
        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results.first?.mood?.id, hopeful.id)
    }

    // MARK: - Moods / tags

    func testAvailableMoodsSeedsOnceAndIsIdempotent() throws {
        let first = try journalRepository.availableMoods()
        let second = try journalRepository.availableMoods()
        XCTAssertFalse(first.isEmpty)
        XCTAssertEqual(first.map(\.id), second.map(\.id), "a second call must not create a duplicate set")
    }

    func testFindOrCreateTagReturnsExistingTagCaseInsensitively() throws {
        let first = try journalRepository.findOrCreateTag(label: "Love")
        let second = try journalRepository.findOrCreateTag(label: "love")
        XCTAssertEqual(first.id, second.id)
    }

    // MARK: - Soft delete vs. purge (step 10)

    func testSoftDeleteMarksButDoesNotPurge() throws {
        let reading = try makeReading()
        let entry = try journalRepository.createEntry(reading: reading, note: "To delete", mood: nil, tags: [])
        let entryID = try XCTUnwrap(entry.id)

        try journalRepository.softDelete(entryID: entryID)

        XCTAssertNotNil(try journalRepository.entry(id: entryID), "still present in the store — only marked, not purged")
        XCTAssertNotNil(try journalRepository.entry(id: entryID)?.deletedAt)
    }

    func testPurgeOnlyRemovesEntriesPastTheGracePeriod() throws {
        let deletionService = JournalDeletionService(journalRepository: journalRepository)
        let now = Date()

        let readingOld = try makeReading()
        let oldEntry = try journalRepository.createEntry(reading: readingOld, note: "Old", mood: nil, tags: [])
        let oldEntryID = try XCTUnwrap(oldEntry.id) // captured before purge invalidates `oldEntry`
        try journalRepository.softDelete(entryID: oldEntryID)
        // Backdate the soft-delete timestamp to simulate "deleted more than 24h ago" —
        // `softDelete` itself always stamps `Date()`, so the test moves the clock instead.
        oldEntry.deletedAt = now.addingTimeInterval(-25 * 60 * 60)
        try context.save()

        let readingRecent = try makeReading()
        let recentEntry = try journalRepository.createEntry(reading: readingRecent, note: "Recent", mood: nil, tags: [])
        let recentEntryID = try XCTUnwrap(recentEntry.id)
        try journalRepository.softDelete(entryID: recentEntryID)

        let purgedCount = try deletionService.purgeExpiredJournalEntries(now: now)

        XCTAssertEqual(purgedCount, 1)
        XCTAssertNil(try journalRepository.entry(id: oldEntryID), "past the 24h grace period — actually purged")
        XCTAssertNotNil(try journalRepository.entry(id: recentEntryID), "still within the grace period — marked, not purged")
    }

    func testDeleteAllJournalContentIsImmediateAndUnconditional() throws {
        let deletionService = JournalDeletionService(journalRepository: journalRepository)
        for _ in 0..<5 {
            let reading = try makeReading()
            try journalRepository.createEntry(reading: reading, note: "Entry", mood: nil, tags: [])
        }
        XCTAssertEqual(try journalRepository.entries(includeArchived: true, includeDeleted: true).count, 5)

        try deletionService.deleteAllJournalContent()

        XCTAssertTrue(try journalRepository.entries(includeArchived: true, includeDeleted: true).isEmpty)
    }

    // MARK: - Performance (step 5: <200ms for a 1,000-entry local corpus)

    func testSearchReturnsWithinBudgetForAThousandEntryCorpus() throws {
        let sampleSize = 1_000
        for index in 0..<sampleSize {
            let reading = try makeReading(question: index == 500 ? "What about my unique career pivot?" : "Question \(index)")
            try journalRepository.createEntry(reading: reading, note: "Note \(index)", mood: nil, tags: [])
        }

        let start = Date()
        let results = try journalRepository.searchEntries(JournalSearchFilter(query: "unique career pivot"))
        let elapsedMs = Date().timeIntervalSince(start) * 1_000

        XCTAssertEqual(results.count, 1)
        XCTAssertLessThan(elapsedMs, 200, "search over a 1,000-entry corpus must return within 200ms")
    }
}
