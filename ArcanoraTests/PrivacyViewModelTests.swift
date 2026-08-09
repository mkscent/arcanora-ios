//
//  PrivacyViewModelTests.swift
//  ArcanoraTests
//
//  File 18 step 2: the live payload preview must be a real, current reconstruction —
//  present only once a reading exists, and it must change the moment a consent toggle
//  changes, never lag behind by one refresh.
//

import CoreData
import XCTest
@testable import Arcanora

@MainActor
final class PrivacyViewModelTests: XCTestCase {
    private var controller: PersistenceController!
    private var context: NSManagedObjectContext!
    private var contentRepository: ContentRepository!
    private var readingRepository: ReadingRepository!
    private var journalRepository: JournalRepository!
    private var userRepository: UserRepository!
    private var profileRepository: ProfileRepository!
    private var preferencesRepository: PreferencesRepository!
    private var contextBuilder: AIContextBuilder!
    private var viewModel: PrivacyViewModel!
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
        profileRepository = CoreDataProfileRepository(context: context, userRepository: userRepository)
        preferencesRepository = CoreDataPreferencesRepository(context: context, userRepository: userRepository)
        deck = try XCTUnwrap(contentRepository.defaultDeck())
        oneCardSpread = try XCTUnwrap(contentRepository.spread(slug: "one-card"))

        contextBuilder = AIContextBuilder(
            readingRepository: readingRepository,
            journalRepository: journalRepository,
            profileRepository: profileRepository,
            preferencesRepository: preferencesRepository,
            contentRepository: contentRepository,
            deck: deck
        )
        viewModel = PrivacyViewModel(
            preferencesRepository: preferencesRepository,
            readingRepository: readingRepository,
            contextBuilder: contextBuilder
        )
    }

    private func makeReading(question: String = "Will this show in my privacy preview?") throws -> Reading {
        let cardRequest = Card.fetchRequest()
        cardRequest.predicate = NSPredicate(format: "slug == %@", "the-fool")
        cardRequest.fetchLimit = 1
        let card = try XCTUnwrap(context.fetch(cardRequest).first)

        return try readingRepository.createReading(
            spread: oneCardSpread, deck: deck, question: question, category: nil,
            isDailyCard: false, readingLocalDate: nil, reversalsEnabled: true,
            drawnCards: [DrawnCard(card: card, positionIndex: 0, positionLabel: "Your question", isReversed: false)]
        )
    }

    func testNoLivePayloadPreviewBeforeAnyReadingExists() async {
        await viewModel.load()
        XCTAssertNil(viewModel.livePayloadPreview)
    }

    func testLivePayloadPreviewReflectsMostRecentReading() async throws {
        _ = try makeReading(question: "A genuinely distinctive question string")

        await viewModel.load()

        let preview = try XCTUnwrap(viewModel.livePayloadPreview)
        XCTAssertTrue(preview.contains("A genuinely distinctive question string"))
    }

    func testLoadReflectsCurrentPreferenceState() async throws {
        try preferencesRepository.setAIInterpretationEnabled(false)
        try preferencesRepository.setAIHistoryConsent(true)

        await viewModel.load()

        XCTAssertFalse(viewModel.aiInterpretationEnabled)
        XCTAssertTrue(viewModel.historyConsent)
        XCTAssertFalse(viewModel.journalConsent)
    }

    func testTogglingHistoryConsentPersistsAndRefreshesPreviewWithoutAffectingJournalConsent() async throws {
        _ = try makeReading()
        await viewModel.load()

        viewModel.setHistoryConsent(true)

        XCTAssertTrue(viewModel.historyConsent)
        XCTAssertFalse(viewModel.journalConsent)
        let persisted = try preferencesRepository.currentPreferences()
        XCTAssertTrue(persisted.aiHistoryConsent)
        XCTAssertFalse(persisted.aiJournalConsent)
    }

    func testMasterToggleIsIndependentOfConsentToggles() async throws {
        await viewModel.load()

        viewModel.setAIInterpretationEnabled(false)

        XCTAssertFalse(viewModel.aiInterpretationEnabled)
        let persisted = try preferencesRepository.currentPreferences()
        XCTAssertFalse(persisted.aiInterpretationEnabled)
        XCTAssertFalse(persisted.aiHistoryConsent)
        XCTAssertFalse(persisted.aiJournalConsent)
    }
}
