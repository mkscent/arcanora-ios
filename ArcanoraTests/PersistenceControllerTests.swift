//
//  PersistenceControllerTests.swift
//  ArcanoraTests
//
//  Covers the three explicit requirements of implementation file 01: immutability
//  enforcement on Reading/ReadingCard, the custom journal merge policy under simulated
//  concurrent edits (§21.4 — this case must have an automated test), and repository
//  round-trips.
//

import CoreData
import XCTest
@testable import Arcanora

final class PersistenceControllerTests: XCTestCase {

    // MARK: - Reading / ReadingCard immutability (§8.1, §11.2)

    func testCompletedReadingRejectsFurtherUpdates() throws {
        let controller = PersistenceController.inMemory
        let context = controller.container.viewContext

        let deck = makeDeck(in: context)
        let spread = makeSpread(in: context, cardCount: 1)
        let card = makeCard(in: context, deck: deck)
        try context.save()

        let readingRepo = CoreDataReadingRepository(context: context)
        let reading = try readingRepo.createReading(
            spread: spread,
            deck: deck,
            question: "What should I focus on?",
            category: "General guidance",
            isDailyCard: false,
            readingLocalDate: nil,
            reversalsEnabled: true,
            drawnCards: [DrawnCard(card: card, positionIndex: 0, positionLabel: "Today", isReversed: false)]
        )

        reading.question = "Can I rewrite history?"
        XCTAssertThrowsError(try context.save(), "a completed Reading must reject further updates")
        context.rollback()
    }

    func testReadingCardRejectsUpdateAfterCreation() throws {
        let controller = PersistenceController.inMemory
        let context = controller.container.viewContext

        let deck = makeDeck(in: context)
        let spread = makeSpread(in: context, cardCount: 1)
        let card = makeCard(in: context, deck: deck)
        try context.save()

        let readingRepo = CoreDataReadingRepository(context: context)
        let reading = try readingRepo.createReading(
            spread: spread, deck: deck, question: nil, category: nil,
            isDailyCard: false, readingLocalDate: nil, reversalsEnabled: true,
            drawnCards: [DrawnCard(card: card, positionIndex: 0, positionLabel: "Today", isReversed: false)]
        )

        let readingCard = try XCTUnwrap(reading.cards.first)
        readingCard.isReversed.toggle()
        XCTAssertThrowsError(try context.save(), "a ReadingCard must reject updates after creation")
        context.rollback()
    }

    // MARK: - Journal merge policy (§16.4 — explicit automated-test requirement)

    func testConcurrentJournalNoteEditsRetainBothVersions() throws {
        let controller = PersistenceController.inMemory

        let journalRepo = CoreDataJournalRepository(context: controller.container.viewContext)
        let entry = try journalRepo.createEntry(reading: nil, note: "Device A: added a morning reflection.", mood: nil, tags: [])

        // Exercise the policy directly against a real NSMergeConflict rather than racing two
        // contexts against each other: constructing the conflict explicitly is the reliable,
        // deterministic way to drive this specific object through `resolve(optimisticLockingConflicts:)`
        // (timing-dependent conflict induction is exactly the kind of flaky test this project's
        // reviewers would reject). `entry.note` stands in for contextA's local, unsaved edit;
        // `persistedSnapshot` stands in for what contextB already committed to the store.
        let conflict = NSMergeConflict(
            source: entry,
            newVersion: 2,
            oldVersion: 1,
            cachedSnapshot: ["note": "Original thought."],
            persistedSnapshot: ["note": "Device B: added an evening reflection."]
        )

        let policy = JournalMergePolicy()
        try policy.resolve(optimisticLockingConflicts: [conflict])

        let finalNote = try XCTUnwrap(entry.note)
        XCTAssertTrue(finalNote.contains("Device A: added a morning reflection."))
        XCTAssertTrue(finalNote.contains("Device B: added an evening reflection."))
        XCTAssertTrue(finalNote.contains("both versions kept"), "no note text may be silently discarded")
    }

    // MARK: - Repository round-trips

    func testUserProfilePreferencesRoundTrip() throws {
        let controller = PersistenceController.inMemory
        let context = controller.container.viewContext
        let userRepo = CoreDataUserRepository(context: context)
        let profileRepo = CoreDataProfileRepository(context: context, userRepository: userRepo)
        let preferencesRepo = CoreDataPreferencesRepository(context: context, userRepository: userRepo)

        let user = try userRepo.currentUser()
        XCTAssertNotNil(user.id)

        try profileRepo.updateOnboardingAnswers(
            interests: ["Love", "Career"], experienceLevel: "newToTarot", readingStyle: "reflective"
        )
        try profileRepo.completeOnboarding()
        let profile = try profileRepo.currentProfile()
        XCTAssertEqual(profile.interests, ["Love", "Career"])
        XCTAssertNotNil(profile.onboardingCompletedAt)

        try preferencesRepo.setReversalsEnabled(false)
        try preferencesRepo.setAIHistoryConsent(true)
        try preferencesRepo.setAIJournalConsent(true)
        let preferences = try preferencesRepo.currentPreferences()
        XCTAssertFalse(preferences.reversalsEnabled)
        XCTAssertTrue(preferences.aiHistoryConsent)
        XCTAssertTrue(preferences.aiJournalConsent)

        try preferencesRepo.setNotificationPreference(category: "dailyCard", isEnabled: true, timeOfDay: nil)
        let notificationPrefs = try preferencesRepo.notificationPreferences()
        XCTAssertEqual(notificationPrefs.count, 1)
        XCTAssertEqual(notificationPrefs.first?.category, "dailyCard")
    }

    func testReadingRepositoryRoundTrip() throws {
        let controller = PersistenceController.inMemory
        let context = controller.container.viewContext

        let deck = makeDeck(in: context)
        let spread = makeSpread(in: context, cardCount: 3)
        let card1 = makeCard(in: context, deck: deck, name: "The Fool")
        let card2 = makeCard(in: context, deck: deck, name: "The Magician")
        let card3 = makeCard(in: context, deck: deck, name: "The High Priestess")
        try context.save()

        let readingRepo = CoreDataReadingRepository(context: context)
        let reading = try readingRepo.createReading(
            spread: spread,
            deck: deck,
            question: "What should I focus on?",
            category: "Career",
            isDailyCard: false,
            readingLocalDate: nil,
            reversalsEnabled: true,
            drawnCards: [
                DrawnCard(card: card1, positionIndex: 0, positionLabel: "Past", isReversed: false),
                DrawnCard(card: card2, positionIndex: 1, positionLabel: "Present", isReversed: true),
                DrawnCard(card: card3, positionIndex: 2, positionLabel: "Future", isReversed: false),
            ]
        )

        XCTAssertEqual(reading.cards.count, 3)
        XCTAssertNotNil(reading.completedAt)
        XCTAssertEqual(reading.sequenceNumber, 1)

        let fetched = try XCTUnwrap(try readingRepo.reading(id: XCTUnwrap(reading.id)))
        XCTAssertEqual(fetched.cards.count, 3)

        let secondReading = try readingRepo.createReading(
            spread: spread, deck: deck, question: nil, category: nil,
            isDailyCard: true, readingLocalDate: "2026-08-08", reversalsEnabled: true,
            drawnCards: [DrawnCard(card: card1, positionIndex: 0, positionLabel: "Today", isReversed: false)]
        )
        XCTAssertEqual(secondReading.sequenceNumber, 2)

        let daily = try readingRepo.dailyCard(localDate: "2026-08-08")
        XCTAssertEqual(daily?.id, secondReading.id)

        let recent = try readingRepo.recentReadings(limit: 10)
        XCTAssertEqual(recent.count, 2)
    }

    func testJournalRepositoryRoundTrip() throws {
        let controller = PersistenceController.inMemory
        let context = controller.container.viewContext

        let mood = Mood(context: context)
        mood.id = UUID()
        mood.label = "Hopeful"
        let tag = Tag(context: context)
        tag.id = UUID()
        tag.label = "career"
        try context.save()

        let journalRepo = CoreDataJournalRepository(context: context)
        let entry = try journalRepo.createEntry(reading: nil, note: "First note.", mood: mood, tags: [tag])
        let entryID = try XCTUnwrap(entry.id)

        try journalRepo.setFavourite(entryID: entryID, isFavourite: true)
        try journalRepo.setArchived(entryID: entryID, isArchived: false)
        try journalRepo.updateNote(entryID: entryID, note: "Updated note.")

        let fetched = try XCTUnwrap(try journalRepo.entry(id: entryID))
        XCTAssertEqual(fetched.note, "Updated note.")
        XCTAssertTrue(fetched.isFavourite)
        XCTAssertEqual(fetched.mood?.label, "Hopeful")
        XCTAssertEqual((fetched.tags as? Set<Tag>)?.count, 1)

        try journalRepo.softDelete(entryID: entryID)
        let visible = try journalRepo.entries(includeArchived: true, includeDeleted: false)
        XCTAssertTrue(visible.isEmpty, "a soft-deleted entry must stop appearing in reads")
        let all = try journalRepo.entries(includeArchived: true, includeDeleted: true)
        XCTAssertEqual(all.count, 1)
    }

    func testContentRepositoryRoundTrip() throws {
        let controller = PersistenceController.inMemory
        let context = controller.container.viewContext

        let deck = makeDeck(in: context, isDefault: true)
        let spread = makeSpread(in: context, cardCount: 1, slug: "daily-card")
        let card = makeCard(in: context, deck: deck, name: "The Fool")

        let meaning = CardMeaning(context: context)
        meaning.id = UUID()
        meaning.deck = deck
        meaning.card = card
        meaning.locale = "en"
        meaning.keywords = ["beginnings", "innocence"]
        try context.save()

        let contentRepo = CoreDataContentRepository(context: context)
        XCTAssertEqual(try contentRepo.defaultDeck()?.id, deck.id)
        XCTAssertEqual(try contentRepo.spread(slug: "daily-card")?.id, spread.id)

        let fetchedMeaning = try contentRepo.cardMeaning(
            cardID: XCTUnwrap(card.id), deckID: XCTUnwrap(deck.id), locale: "en"
        )
        XCTAssertEqual(fetchedMeaning?.keywords, ["beginnings", "innocence"])
    }

    func testInsightRepositoryRoundTrip() throws {
        let controller = PersistenceController.inMemory
        let context = controller.container.viewContext
        let insightRepo = CoreDataInsightRepository(context: context)

        let run = try insightRepo.recordRun(
            sampleReadingCount: 32,
            sampleJournalCount: 12,
            engineVersion: "1.0",
            insights: [
                InsightDraft(
                    type: "suitDistribution",
                    summary: "You've drawn Cups in 34% of your readings — well above the usual 18%.",
                    detail: nil,
                    deviationScore: 2.1,
                    sampleSize: 32,
                    isSurfaced: true
                ),
            ]
        )
        XCTAssertEqual(run.insights?.count, 1)

        let latest = try insightRepo.latestRun()
        XCTAssertEqual(latest?.id, run.id)

        let surfaced = try insightRepo.surfacedInsight()
        XCTAssertEqual(surfaced?.type, "suitDistribution")
    }

    // MARK: - Local-only mode never blocks reads/writes (§16.2, §16.5)

    func testLocalStoreWorksWithoutSyncStatusMonitoring() throws {
        // `.inMemory` never begins sync monitoring at all, which is the harshest version of
        // "not signed in to iCloud" — if repositories still work, they work regardless of
        // iCloud state, since they never depend on it.
        let controller = PersistenceController.inMemory
        XCTAssertEqual(controller.syncStatusMonitor.status, .localOnly)

        let userRepo = CoreDataUserRepository(context: controller.container.viewContext)
        XCTAssertNoThrow(try userRepo.currentUser())
    }

    // MARK: - Helpers

    private func fetchEntry(id: UUID, in context: NSManagedObjectContext) throws -> JournalEntry? {
        let request = JournalEntry.fetchRequest()
        request.predicate = NSPredicate(format: "id == %@", id as CVarArg)
        request.fetchLimit = 1
        return try context.fetch(request).first
    }

    private func makeDeck(in context: NSManagedObjectContext, isDefault: Bool = false) -> Deck {
        let deck = Deck(context: context)
        deck.id = UUID()
        deck.name = "Smith-Waite classic 78-card tradition"
        deck.slug = "classic"
        deck.isDefault = isDefault
        return deck
    }

    private func makeSpread(in context: NSManagedObjectContext, cardCount: Int, slug: String = "one-card") -> Spread {
        let spread = Spread(context: context)
        spread.id = UUID()
        spread.name = "One Card"
        spread.slug = slug
        spread.cardCount = Int32(cardCount)
        return spread
    }

    private func makeCard(in context: NSManagedObjectContext, deck: Deck, name: String = "The Fool") -> Card {
        let card = Card(context: context)
        card.id = UUID()
        card.name = name
        card.arcana = "major"
        card.deck = deck
        return card
    }
}
