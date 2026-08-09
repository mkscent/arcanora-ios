//
//  ReadingFlowViewModelTests.swift
//  ArcanoraTests
//
//  Covers implementation file 05's core state machine: multi-card draw requires one tap
//  per position without pre-drawing, Daily Card determinism reuses file 03's engine
//  correctly, AI streaming/timeout/retry, offline entry points, and free-tier blocking.
//

import CoreData
import XCTest
@testable import Arcanora

private final class FakeNetworkStatus: NetworkStatusProviding {
    var isConnected = true
}

private final class FakeAIInterpretationClient: AIInterpretationClient {
    enum Behavior {
        case succeed(chunks: [String])
        case fail
        case hang
    }

    var behavior: Behavior = .succeed(chunks: ["Hello", " there."])
    private(set) var requestCount = 0

    func streamInterpretation(request: AIInterpretationRequest) -> AsyncThrowingStream<String, Error> {
        requestCount += 1
        let behavior = behavior
        return AsyncThrowingStream { continuation in
            Task {
                switch behavior {
                case .succeed(let chunks):
                    for chunk in chunks {
                        continuation.yield(chunk)
                    }
                    continuation.finish()
                case .fail:
                    continuation.finish(throwing: AIInterpretationClientError.notYetImplemented)
                case .hang:
                    try? await Task.sleep(nanoseconds: 3_600_000_000_000)
                }
            }
        }
    }
}

@MainActor
final class ReadingFlowViewModelTests: XCTestCase {
    private var controller: PersistenceController!
    private var context: NSManagedObjectContext!
    private var contentRepository: ContentRepository!
    private var readingRepository: ReadingRepository!
    private var deck: Deck!
    private var oneCardSpread: Spread!
    private var pastPresentFutureSpread: Spread!
    private var aiClient: FakeAIInterpretationClient!
    private var networkStatus: FakeNetworkStatus!

    override func setUpWithError() throws {
        controller = .inMemory
        context = controller.container.viewContext
        UserDefaults.standard.removeObject(forKey: "arcanora.content.loadedContentVersion")
        try ContentLoader(context: context).loadBundledContentIfNeeded()

        contentRepository = CoreDataContentRepository(context: context)
        readingRepository = CoreDataReadingRepository(context: context)
        deck = try XCTUnwrap(contentRepository.defaultDeck())
        oneCardSpread = try XCTUnwrap(contentRepository.spread(slug: "one-card"))
        pastPresentFutureSpread = try XCTUnwrap(contentRepository.spread(slug: "past-present-future"))
        aiClient = FakeAIInterpretationClient()
        networkStatus = FakeNetworkStatus()
    }

    private func makeViewModel(
        entryContext: ReadingFlowEntryContext,
        isExemptFromAllowance: Bool = false,
        slowHintMs: UInt64 = 40,
        hardTimeoutMs: UInt64 = 120
    ) -> ReadingFlowViewModel {
        let userRepository = CoreDataUserRepository(context: context)
        let profileRepository = CoreDataProfileRepository(context: context, userRepository: userRepository)
        let preferencesRepository = CoreDataPreferencesRepository(context: context, userRepository: userRepository)
        let subscriptionStatus = CoreDataSubscriptionStatusProvider(userRepository: userRepository)
        let entitlementGate = EntitlementGate(readingRepository: readingRepository, subscriptionStatus: subscriptionStatus)
        let drawEngine = DrawEngine(readingRepository: readingRepository, preferencesRepository: preferencesRepository)
        let contextBuilder = AIContextBuilder(
            readingRepository: readingRepository,
            journalRepository: CoreDataJournalRepository(context: context),
            profileRepository: profileRepository,
            preferencesRepository: preferencesRepository,
            contentRepository: contentRepository,
            deck: deck
        )

        return ReadingFlowViewModel(
            entryContext: entryContext,
            deck: deck,
            availableSpreads: [oneCardSpread, pastPresentFutureSpread],
            drawEngine: drawEngine,
            contentRepository: contentRepository,
            entitlementGate: entitlementGate,
            aiClient: aiClient,
            contextBuilder: contextBuilder,
            networkStatus: networkStatus,
            aiConversationRepository: CoreDataAIConversationRepository(context: context),
            aiConversationClient: UnavailableAIConversationClient(),
            isExemptFromAllowance: isExemptFromAllowance,
            slowHintDelayNanoseconds: slowHintMs * 1_000_000,
            hardTimeoutNanoseconds: hardTimeoutMs * 1_000_000
        )
    }

    // MARK: - Entry contexts and step gating

    func testDailyCardEntrySkipsQuestionStep() {
        let viewModel = makeViewModel(entryContext: .dailyCard)
        XCTAssertEqual(viewModel.step, .draw)
        XCTAssertFalse(viewModel.showsQuestionStep)
    }

    func testPresetSpreadEntryShowsQuestionWithoutSpreadPicker() {
        let viewModel = makeViewModel(entryContext: .presetSpread(oneCardSpread))
        XCTAssertEqual(viewModel.step, .question)
        XCTAssertTrue(viewModel.showsQuestionStep)
        XCTAssertFalse(viewModel.showsSpreadSelector)
        XCTAssertEqual(viewModel.selectedSpread?.id, oneCardSpread.id)
    }

    func testReadTabEntryShowsSpreadSelector() {
        let viewModel = makeViewModel(entryContext: .spreadSelection)
        XCTAssertTrue(viewModel.showsSpreadSelector)
        XCTAssertNil(viewModel.selectedSpread)
    }

    // MARK: - Draw step: multi-card requires one tap per position, no pre-draw

    func testMultiCardDrawRequiresOneTapPerPositionAndDrawsExactlyOnce() {
        let viewModel = makeViewModel(entryContext: .presetSpread(pastPresentFutureSpread))
        viewModel.confirmQuestionAndProceedToDraw()
        XCTAssertEqual(viewModel.step, .draw)

        viewModel.handleDeckTap()
        XCTAssertEqual(viewModel.step, .draw, "first tap must not jump straight to reveal for a 3-card spread")
        let readingAfterFirstTap = viewModel.reading
        XCTAssertNotNil(readingAfterFirstTap, "the draw happens on the first tap")

        viewModel.handleDeckTap()
        XCTAssertEqual(viewModel.step, .draw)
        XCTAssertEqual(viewModel.reading?.id, readingAfterFirstTap?.id, "still the same reading — never drawn twice")

        viewModel.handleDeckTap()
        XCTAssertEqual(viewModel.step, .reveal, "the third tap for a 3-card spread completes the draw step")
        XCTAssertEqual(viewModel.reading?.id, readingAfterFirstTap?.id)
        XCTAssertEqual(viewModel.orderedReadingCards.count, 3)
    }

    func testSingleCardDrawAdvancesOnFirstTap() {
        let viewModel = makeViewModel(entryContext: .presetSpread(oneCardSpread))
        viewModel.confirmQuestionAndProceedToDraw()
        viewModel.handleDeckTap()
        XCTAssertEqual(viewModel.step, .reveal)
        XCTAssertEqual(viewModel.orderedReadingCards.count, 1)
        XCTAssertNil(viewModel.drawErrorMessage, "§6.10 Error state must stay absent on the happy path, not just present on failure")
    }

    func testRevealContentCarriesTheP0ArtworkDescriptionForVoiceOver() throws {
        let viewModel = makeViewModel(entryContext: .presetSpread(oneCardSpread))
        viewModel.confirmQuestionAndProceedToDraw()
        viewModel.handleDeckTap()
        let card = try XCTUnwrap(viewModel.orderedReadingCards.first)

        let content = viewModel.revealContent(for: card)

        XCTAssertNotNil(content.artworkDescription, "§6.11: every drawn card must carry its written artwork description through to the reveal")
        XCTAssertFalse(content.artworkDescription?.isEmpty ?? true)
    }

    func testDailyCardTapDrawsAndAdvancesToReveal() {
        let viewModel = makeViewModel(entryContext: .dailyCard)
        viewModel.handleDeckTap()
        XCTAssertEqual(viewModel.step, .reveal)
        XCTAssertEqual(viewModel.orderedReadingCards.count, 1)
        XCTAssertEqual(viewModel.reading?.isDailyCard, true)
    }

    func testDailyCardAlreadyDrawnSkipsRevealAndGoesStraightToInterpretation() {
        let viewModel = makeViewModel(entryContext: .dailyCard)
        viewModel.handleDeckTap()
        XCTAssertEqual(viewModel.step, .reveal)
        let firstReadingID = viewModel.reading?.id

        let secondAttempt = makeViewModel(entryContext: .dailyCard)
        secondAttempt.handleDeckTap()
        XCTAssertEqual(secondAttempt.step, .interpretation, "already drawn today — show it directly, no reveal ceremony, no new draw")
        XCTAssertEqual(secondAttempt.reading?.id, firstReadingID)
    }

    // MARK: - Free-tier blocking at flow entry

    func testExhaustedOneCardAllowanceBlocksBeforeDrawStep() throws {
        // Use up the free weekly one-card allowance for real, via the same engine path.
        let userRepository = CoreDataUserRepository(context: context)
        let preferencesRepository = CoreDataPreferencesRepository(context: context, userRepository: userRepository)
        let drawEngine = DrawEngine(readingRepository: readingRepository, preferencesRepository: preferencesRepository)
        for _ in 0..<3 {
            try drawEngine.draw(spread: oneCardSpread, deck: deck, question: nil, category: nil)
        }

        let viewModel = makeViewModel(entryContext: .presetSpread(oneCardSpread))
        viewModel.confirmQuestionAndProceedToDraw()

        XCTAssertEqual(viewModel.step, .question, "must not proceed to the draw step once the limit is hit")
        guard case .limitReached(let message) = viewModel.blockedByAllowance else {
            return XCTFail("expected the paywall trigger to fire naming the specific limit")
        }
        XCTAssertTrue(message.contains("one-card"))
    }

    /// §7.2 step 5: onboarding's first reading is exempt from every free-tier allowance —
    /// this is the mechanism file 07 relies on, so it must hold even when the allowance is
    /// already fully exhausted.
    func testExemptFlowProceedsPastAnExhaustedAllowance() throws {
        let userRepository = CoreDataUserRepository(context: context)
        let preferencesRepository = CoreDataPreferencesRepository(context: context, userRepository: userRepository)
        let drawEngine = DrawEngine(readingRepository: readingRepository, preferencesRepository: preferencesRepository)
        for _ in 0..<3 {
            try drawEngine.draw(spread: oneCardSpread, deck: deck, question: nil, category: nil)
        }

        let viewModel = makeViewModel(entryContext: .presetSpread(oneCardSpread), isExemptFromAllowance: true)
        viewModel.confirmQuestionAndProceedToDraw()

        XCTAssertEqual(viewModel.step, .draw, "an exempt flow must proceed regardless of allowance state")
        XCTAssertNil(viewModel.blockedByAllowance)
    }

    // MARK: - AI interpretation streaming

    func testInterpretationStreamsAndCompletes() async throws {
        let viewModel = makeViewModel(entryContext: .presetSpread(oneCardSpread))
        viewModel.confirmQuestionAndProceedToDraw()
        viewModel.handleDeckTap()
        let reading = try XCTUnwrap(viewModel.reading)

        aiClient.behavior = .succeed(chunks: ["The Fool", " suggests a fresh start."])
        viewModel.beginInterpretation(for: reading)

        for _ in 0..<50 where viewModel.interpretation.phase != .complete {
            try await Task.sleep(nanoseconds: 20_000_000)
        }

        XCTAssertEqual(viewModel.interpretation.phase, .complete)
        XCTAssertEqual(viewModel.interpretation.text, "The Fool suggests a fresh start.")
    }

    func testHardTimeoutRetainsPartialTextAndOffersRetry() async throws {
        let viewModel = makeViewModel(entryContext: .presetSpread(oneCardSpread), hardTimeoutMs: 60)
        viewModel.confirmQuestionAndProceedToDraw()
        viewModel.handleDeckTap()
        let reading = try XCTUnwrap(viewModel.reading)

        aiClient.behavior = .hang
        viewModel.beginInterpretation(for: reading)

        try await Task.sleep(nanoseconds: 200_000_000) // past the 60ms hard timeout
        XCTAssertEqual(viewModel.interpretation.phase, .timedOut)

        // Retry is the same persistent entry point used after reconnection (§16.5).
        aiClient.behavior = .succeed(chunks: ["Recovered."])
        viewModel.retryInterpretation()
        for _ in 0..<50 where viewModel.interpretation.phase != .complete {
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertEqual(viewModel.interpretation.phase, .complete)
        XCTAssertEqual(viewModel.interpretation.text, "Recovered.")
    }

    func testOfflineBeginInterpretationShowsUnavailableWithoutCallingTheClient() throws {
        let viewModel = makeViewModel(entryContext: .presetSpread(oneCardSpread))
        viewModel.confirmQuestionAndProceedToDraw()
        viewModel.handleDeckTap()
        let reading = try XCTUnwrap(viewModel.reading)

        networkStatus.isConnected = false
        viewModel.beginInterpretation(for: reading)

        guard case .unavailable = viewModel.interpretation.phase else {
            return XCTFail("offline must render the AI entry point disabled with a reason, not attempt the request")
        }
        XCTAssertEqual(aiClient.requestCount, 0)
    }

    func testShareAllowanceIsPremiumOnlyUnlessExempt() throws {
        let userRepository = CoreDataUserRepository(context: context)
        let subscriptionRepository = CoreDataSubscriptionRepository(context: context, userRepository: userRepository)

        let freeViewModel = makeViewModel(entryContext: .presetSpread(oneCardSpread))
        guard case .limitReached = freeViewModel.shareAllowance() else {
            return XCTFail("expected sharing to be blocked on free tier")
        }

        try subscriptionRepository.updateFromValidatedEntitlement(tier: .premium, source: "test", expiresAt: nil, validatedAt: Date())
        let premiumViewModel = makeViewModel(entryContext: .presetSpread(oneCardSpread))
        XCTAssertEqual(premiumViewModel.shareAllowance(), .allowed)

        try subscriptionRepository.updateFromValidatedEntitlement(tier: .free, source: "test", expiresAt: nil, validatedAt: Date())
        let exemptViewModel = makeViewModel(entryContext: .presetSpread(oneCardSpread), isExemptFromAllowance: true)
        XCTAssertEqual(exemptViewModel.shareAllowance(), .allowed, "onboarding's exempt first reading must not be blocked from sharing either")
    }

    func testShareCardViewModelDefaultsToCardNameAndTraditionalMeaningOnly() throws {
        let viewModel = makeViewModel(entryContext: .presetSpread(oneCardSpread))
        viewModel.confirmQuestionAndProceedToDraw()
        viewModel.handleDeckTap()

        let shareCardViewModel = try XCTUnwrap(viewModel.makeShareCardViewModel())

        XCTAssertTrue(shareCardViewModel.options.includeTraditionalMeaning)
        XCTAssertFalse(shareCardViewModel.options.includeQuestion)
        XCTAssertFalse(shareCardViewModel.options.includeJournalNote)
        XCTAssertFalse(shareCardViewModel.options.includeAIInterpretation)

        let content = shareCardViewModel.content
        XCTAssertFalse(shareCardViewModel.cards.isEmpty)
        XCTAssertNotNil(content.traditionalMeaning, "traditional meaning is default-visible per file 20 step 5")
        XCTAssertNil(content.question, "never included by default")
        XCTAssertNil(content.journalNote, "never included by default")
        XCTAssertNil(content.aiInterpretation, "never included by default")
    }

    func testMasterToggleOffBypassesTheAIGatewayEntirelyNotJustContextLayers() throws {
        let userRepository = CoreDataUserRepository(context: context)
        let preferencesRepository = CoreDataPreferencesRepository(context: context, userRepository: userRepository)
        try preferencesRepository.setAIHistoryConsent(true)
        try preferencesRepository.setAIJournalConsent(true)
        try preferencesRepository.setAIInterpretationEnabled(false)

        let viewModel = makeViewModel(entryContext: .presetSpread(oneCardSpread))
        viewModel.confirmQuestionAndProceedToDraw()
        viewModel.handleDeckTap()
        let reading = try XCTUnwrap(viewModel.reading)

        viewModel.beginInterpretation(for: reading)

        guard case .unavailable = viewModel.interpretation.phase else {
            return XCTFail("the master toggle must short-circuit before any AI client call is even attempted")
        }
        XCTAssertEqual(aiClient.requestCount, 0, "turning off AI interpretation must bypass the gateway entirely, not just omit context layers")
        XCTAssertNil(viewModel.consentPromptRequest, "no consent prompt should ever appear while AI interpretation itself is off")
    }

    // MARK: - Traditional meaning renders with zero network dependency

    func testTraditionalMeaningIsAvailableImmediatelyAfterDraw() throws {
        let viewModel = makeViewModel(entryContext: .presetSpread(oneCardSpread))
        viewModel.confirmQuestionAndProceedToDraw()
        viewModel.handleDeckTap()
        let card = try XCTUnwrap(viewModel.orderedReadingCards.first)

        XCTAssertFalse(viewModel.traditionalMeaningText(for: card).isEmpty)
        XCTAssertEqual(aiClient.requestCount, 0, "reading the traditional meaning must never touch the AI client")
    }
}
