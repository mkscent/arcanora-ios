//
//  AIConversationSheetViewModelTests.swift
//  ArcanoraTests
//
//  Covers implementation file 12's view-model behavior: the seeded interpretation message
//  persists but never re-renders inside the sheet, up to 3 chips render with the
//  clarification chip always present, a normal follow-up streams and persists both turns,
//  file 10/11's suppressed/paywall terminal events are handled distinctly from a normal
//  completion, a typed clarification request never reaches the AI client, offline blocks
//  sending entirely, and reopening the sheet reloads a previously persisted transcript.
//

import CoreData
import XCTest
@testable import Arcanora

private final class FakeNetworkStatus: NetworkStatusProviding {
    var isConnected = true
}

private final class FakeAIConversationClient: AIConversationClient {
    enum Behavior {
        case succeed(chunks: [String])
        case suppressed(message: String)
        case paywall(message: String)
        case fail
    }

    var behavior: Behavior = .succeed(chunks: ["Hello", " there."])
    var chipsResult: Result<[String], Error> = .success(["Tell me more", "What about love?"])
    private(set) var streamCallCount = 0

    func streamFollowUp(request: AIFollowUpRequest) -> AsyncThrowingStream<AIConversationStreamEvent, Error> {
        streamCallCount += 1
        let behavior = behavior
        return AsyncThrowingStream { continuation in
            Task {
                switch behavior {
                case .succeed(let chunks):
                    for chunk in chunks { continuation.yield(.token(chunk)) }
                    continuation.yield(.done)
                    continuation.finish()
                case .suppressed(let message):
                    continuation.yield(.suppressed(supportMessage: message, crisisMarket: "US"))
                    continuation.finish()
                case .paywall(let message):
                    continuation.yield(.paywall(message: message))
                    continuation.finish()
                case .fail:
                    continuation.finish(throwing: AIConversationClientError.notYetImplemented)
                }
            }
        }
    }

    func suggestedFollowUpChips(for reading: Reading, interpretationText: String) async throws -> [String] {
        try chipsResult.get()
    }
}

@MainActor
final class AIConversationSheetViewModelTests: XCTestCase {
    private var controller: PersistenceController!
    private var context: NSManagedObjectContext!
    private var contentRepository: ContentRepository!
    private var readingRepository: ReadingRepository!
    private var conversationRepository: AIConversationRepository!
    private var deck: Deck!
    private var oneCardSpread: Spread!
    private var drawEngine: DrawEngine!
    private var contextBuilder: AIContextBuilder!
    private var aiClient: FakeAIConversationClient!
    private var networkStatus: FakeNetworkStatus!
    private var reading: Reading!

    override func setUpWithError() throws {
        controller = .inMemory
        context = controller.container.viewContext
        UserDefaults.standard.removeObject(forKey: "arcanora.content.loadedContentVersion")
        try ContentLoader(context: context).loadBundledContentIfNeeded()

        contentRepository = CoreDataContentRepository(context: context)
        readingRepository = CoreDataReadingRepository(context: context)
        let userRepository = CoreDataUserRepository(context: context)
        let profileRepository = CoreDataProfileRepository(context: context, userRepository: userRepository)
        let preferencesRepository = CoreDataPreferencesRepository(context: context, userRepository: userRepository)
        let journalRepository = CoreDataJournalRepository(context: context)
        conversationRepository = CoreDataAIConversationRepository(context: context)

        deck = try XCTUnwrap(contentRepository.defaultDeck())
        oneCardSpread = try XCTUnwrap(contentRepository.spread(slug: "one-card"))
        drawEngine = DrawEngine(readingRepository: readingRepository, preferencesRepository: preferencesRepository)
        contextBuilder = AIContextBuilder(
            readingRepository: readingRepository,
            journalRepository: journalRepository,
            profileRepository: profileRepository,
            preferencesRepository: preferencesRepository,
            contentRepository: contentRepository,
            deck: deck
        )
        aiClient = FakeAIConversationClient()
        networkStatus = FakeNetworkStatus()
        reading = try drawEngine.draw(spread: oneCardSpread, deck: deck, question: "What should I focus on?", category: "Career")
    }

    private func makeViewModel(interpretationText: String = "Interpretation text.") -> AIConversationSheetViewModel {
        AIConversationSheetViewModel(
            reading: reading,
            deck: deck,
            initialInterpretationText: interpretationText,
            contentRepository: contentRepository,
            drawEngine: drawEngine,
            contextBuilder: contextBuilder,
            conversationRepository: conversationRepository,
            aiClient: aiClient,
            networkStatus: networkStatus
        )
    }

    private func settle(nanoseconds: UInt64 = 100_000_000) async throws {
        try await Task.sleep(nanoseconds: nanoseconds)
    }

    // MARK: - Load / seed

    func testLoadOrCreateConversationSeedsInterpretationButNeverDisplaysItAsAMessage() async throws {
        let viewModel = makeViewModel(interpretationText: "The Fool suggests a fresh start.")
        viewModel.loadOrCreateConversation()
        try await settle()

        XCTAssertTrue(viewModel.messages.isEmpty, "the seeded interpretation is already visible above the sheet, not repeated inside it")

        let conversation = try XCTUnwrap(try conversationRepository.conversation(for: reading))
        let stored = conversationRepository.messages(in: conversation)
        XCTAssertEqual(stored.count, 1)
        XCTAssertEqual(stored.first?.content, "The Fool suggests a fresh start.")
        XCTAssertEqual(stored.first?.role, AIMessageRole.assistant.rawValue)
    }

    func testChipsAlwaysIncludeTheClarificationChipPlusUpToTwoSuggestedOnes() async throws {
        aiClient.chipsResult = .success(["Tell me more", "What about love?", "A chip that should be dropped"])
        let viewModel = makeViewModel()
        viewModel.loadOrCreateConversation()
        try await settle()

        XCTAssertEqual(viewModel.chips.first, AIConversationSheetViewModel.clarificationChipTitle)
        XCTAssertEqual(viewModel.chips.count, 3, "clarification chip + at most 2 AI-suggested ones, 3 total (step 3's \"up to 3\")")
    }

    func testChipsGracefullyDegradeToJustTheClarificationChipWhenSuggestionsFail() async throws {
        aiClient.chipsResult = .failure(AIConversationClientError.notYetImplemented)
        let viewModel = makeViewModel()
        viewModel.loadOrCreateConversation()
        try await settle()

        XCTAssertEqual(viewModel.chips, [AIConversationSheetViewModel.clarificationChipTitle])
    }

    // MARK: - Sending a follow-up

    func testSendMessageStreamsTokensAndPersistsBothTurns() async throws {
        aiClient.behavior = .succeed(chunks: ["The Fool ", "points toward a fresh start."])
        let viewModel = makeViewModel()
        viewModel.loadOrCreateConversation()
        try await settle()

        viewModel.draftText = "What about my career?"
        viewModel.sendMessage()
        try await settle()

        XCTAssertEqual(viewModel.messages.map(\.role), [.user, .assistant])
        XCTAssertEqual(viewModel.messages.last?.content, "The Fool points toward a fresh start.")
        XCTAssertTrue(viewModel.draftText.isEmpty)

        let conversation = try XCTUnwrap(try conversationRepository.conversation(for: reading))
        XCTAssertEqual(conversationRepository.messages(in: conversation).count, 3, "seed + user turn + assistant turn")
    }

    func testSuppressedEventReplacesTheAssistantTurnWithTheSupportMessage() async throws {
        aiClient.behavior = .suppressed(message: "It sounds like things are really hard right now. Support resources: 988.")
        let viewModel = makeViewModel()
        viewModel.loadOrCreateConversation()
        try await settle()

        viewModel.draftText = "I don't want to be here anymore"
        viewModel.sendMessage()
        try await settle()

        XCTAssertEqual(viewModel.messages.last?.role, .assistant)
        XCTAssertEqual(viewModel.messages.last?.content, "It sounds like things are really hard right now. Support resources: 988.")
        XCTAssertNil(viewModel.pausedReason)
    }

    func testPaywallEventPausesInputAndNeverPersistsAnEmptyAssistantTurn() async throws {
        aiClient.behavior = .paywall(message: "You've reached your monthly follow-up limit.")
        let viewModel = makeViewModel()
        viewModel.loadOrCreateConversation()
        try await settle()

        viewModel.draftText = "One more question"
        viewModel.sendMessage()
        try await settle()

        XCTAssertEqual(viewModel.pausedReason, "You've reached your monthly follow-up limit.")
        XCTAssertTrue(viewModel.isInputDisabled)
        XCTAssertEqual(viewModel.messages.map(\.role), [.user], "the empty assistant placeholder must be removed, not left dangling")

        let conversation = try XCTUnwrap(try conversationRepository.conversation(for: reading))
        XCTAssertFalse(conversationRepository.messages(in: conversation).contains { $0.content?.isEmpty ?? true })
    }

    func testFailedStreamRemovesThePlaceholderAndSurfacesAnError() async throws {
        aiClient.behavior = .fail
        let viewModel = makeViewModel()
        viewModel.loadOrCreateConversation()
        try await settle()

        viewModel.draftText = "What about my career?"
        viewModel.sendMessage()
        try await settle()

        XCTAssertEqual(viewModel.messages.map(\.role), [.user], "no empty assistant bubble left behind on failure")
        XCTAssertNotNil(viewModel.errorMessage)
    }

    // MARK: - Clarification-card flow

    func testClarificationChipTapDrawsACardWithoutCallingTheAIClient() async throws {
        let viewModel = makeViewModel()
        viewModel.loadOrCreateConversation()
        try await settle()

        viewModel.handleChipTapped(AIConversationSheetViewModel.clarificationChipTitle)
        try await settle()

        XCTAssertEqual(aiClient.streamCallCount, 0)
        XCTAssertNotNil(viewModel.pendingClarificationCard)
        XCTAssertEqual(reading.cards.count, 2)

        let cardName = viewModel.pendingClarificationCard?.readingCard.card?.name
        viewModel.handleClarificationRevealComplete()
        try await settle()

        XCTAssertNil(viewModel.pendingClarificationCard)
        XCTAssertTrue(viewModel.messages.contains { $0.role == .system && $0.content.contains(cardName ?? "\u{0}") })
    }

    func testTypedClarificationRequestTriggersADrawWithoutStreaming() async throws {
        let viewModel = makeViewModel()
        viewModel.loadOrCreateConversation()
        try await settle()

        viewModel.draftText = "Can you draw a clarifying card?"
        viewModel.sendMessage()
        try await settle()

        XCTAssertEqual(aiClient.streamCallCount, 0, "a detected clarification request must not also hit the AI gateway")
        XCTAssertEqual(reading.cards.count, 2)
    }

    // MARK: - Offline

    func testOfflineBlocksSendingBeforeAnythingIsAppended() async throws {
        networkStatus.isConnected = false
        let viewModel = makeViewModel()
        viewModel.loadOrCreateConversation()
        try await settle()

        viewModel.draftText = "Are you there?"
        viewModel.sendMessage()
        try await settle()

        XCTAssertTrue(viewModel.messages.isEmpty)
        XCTAssertEqual(aiClient.streamCallCount, 0)
        XCTAssertEqual(viewModel.draftText, "Are you there?", "the draft must not be cleared for a message that was never sent")
    }

    // MARK: - Reopening the sheet

    func testReopeningTheSheetReloadsAPreviouslyPersistedFollowUp() async throws {
        aiClient.behavior = .succeed(chunks: ["A reply."])
        let first = makeViewModel()
        first.loadOrCreateConversation()
        try await settle()
        first.draftText = "First question"
        first.sendMessage()
        try await settle()

        let second = makeViewModel()
        second.loadOrCreateConversation()
        try await settle()

        XCTAssertEqual(second.messages.map(\.content), ["First question", "A reply."])
    }
}
