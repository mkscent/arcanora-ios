//
//  FullAccountDeletionServiceTests.swift
//  ArcanoraTests
//
//  File 18 step 11: "delete everything" must wipe every user-data entity, leave seeded
//  reference content (deck, cards, curated moods/tags) untouched, and leave the app in a
//  usable fresh-install state afterward — not a half-deleted or crashing one.
//

import CoreData
import XCTest
@testable import Arcanora

final class FullAccountDeletionServiceTests: XCTestCase {
    private var controller: PersistenceController!
    private var context: NSManagedObjectContext!
    private var contentRepository: ContentRepository!
    private var readingRepository: ReadingRepository!
    private var journalRepository: JournalRepository!
    private var userRepository: UserRepository!
    private var preferencesRepository: PreferencesRepository!
    private var cardFavouriteRepository: CardFavouriteRepository!
    private var insightRepository: InsightRepository!
    private var deletionService: FullAccountDeletionService!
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
        userRepository = CoreDataUserRepository(context: context)
        preferencesRepository = CoreDataPreferencesRepository(context: context, userRepository: userRepository)
        cardFavouriteRepository = CoreDataCardFavouriteRepository(context: context)
        insightRepository = CoreDataInsightRepository(context: context)
        let journalDeletionService = JournalDeletionService(journalRepository: journalRepository)
        deletionService = CoreDataFullAccountDeletionService(
            context: context,
            journalDeletionService: journalDeletionService,
            userRepository: userRepository
        )

        deck = try XCTUnwrap(contentRepository.defaultDeck())
        oneCardSpread = try XCTUnwrap(contentRepository.spread(slug: "one-card"))
    }

    private func makeReading(cardSlug: String = "the-fool") throws -> Reading {
        let cardRequest = Card.fetchRequest()
        cardRequest.predicate = NSPredicate(format: "slug == %@", cardSlug)
        cardRequest.fetchLimit = 1
        let card = try XCTUnwrap(context.fetch(cardRequest).first)

        return try readingRepository.createReading(
            spread: oneCardSpread, deck: deck, question: "Will this be deleted?", category: nil,
            isDailyCard: false, readingLocalDate: nil, reversalsEnabled: true,
            drawnCards: [DrawnCard(card: card, positionIndex: 0, positionLabel: "Your question", isReversed: false)]
        )
    }

    func testDeleteEverythingWipesReadingsJournalFavouritesAndInsights() throws {
        let reading = try makeReading()
        _ = try journalRepository.createEntry(reading: reading, note: "A private note", mood: nil, tags: [])
        try cardFavouriteRepository.setFavourite(cardSlug: "the-fool", isFavourite: true)
        _ = try insightRepository.recordRun(
            sampleReadingCount: 1, sampleJournalCount: 1, engineVersion: "1.0",
            insights: [InsightDraft(type: "test", summary: "summary", detail: nil, deviationScore: nil, sampleSize: nil, isSurfaced: false)]
        )
        let customTag = try journalRepository.findOrCreateTag(label: "My custom tag")
        XCTAssertFalse(customTag.isCurated)

        try deletionService.deleteEverything()

        XCTAssertTrue(try readingRepository.readingsForAnalysis().isEmpty)
        XCTAssertTrue(try journalRepository.entries(includeArchived: true, includeDeleted: true).isEmpty)
        XCTAssertTrue(try cardFavouriteRepository.favouriteSlugs().isEmpty)
        XCTAssertNil(try insightRepository.latestRun())

        let tagRequest = Tag.fetchRequest()
        tagRequest.predicate = NSPredicate(format: "label == %@", "My custom tag")
        XCTAssertTrue(try context.fetch(tagRequest).isEmpty)
    }

    func testDeleteEverythingPreservesSeededReferenceContent() throws {
        _ = try makeReading()

        try deletionService.deleteEverything()

        XCTAssertNotNil(try contentRepository.defaultDeck())
        XCTAssertNotNil(try contentRepository.spread(slug: "one-card"))
        let curatedMoods = try journalRepository.availableMoods()
        XCTAssertFalse(curatedMoods.isEmpty)
    }

    func testDeleteEverythingLeavesAFreshUsableSingletonUser() throws {
        try preferencesRepository.setAIHistoryConsent(true)
        try preferencesRepository.setAIInterpretationEnabled(false)

        try deletionService.deleteEverything()

        let freshPreferences = try preferencesRepository.currentPreferences()
        XCTAssertFalse(freshPreferences.aiHistoryConsent)
        XCTAssertTrue(freshPreferences.aiInterpretationEnabled)

        let profileRepository = CoreDataProfileRepository(context: context, userRepository: userRepository)
        let freshProfile = try profileRepository.currentProfile()
        XCTAssertNil(freshProfile.onboardingCompletedAt)
    }

    func testDeleteEverythingClearsLocalSubscriptionCacheWithoutTouchingContentRepositories() throws {
        let subscriptionRepository = CoreDataSubscriptionRepository(context: context, userRepository: userRepository)
        try subscriptionRepository.updateFromValidatedEntitlement(tier: .premium, source: "revenuecat", expiresAt: nil, validatedAt: Date())

        try deletionService.deleteEverything()

        let user = try userRepository.currentUser()
        XCTAssertEqual(user.subscription?.tier, "free")
    }
}
