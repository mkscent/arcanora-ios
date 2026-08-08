//
//  AIConversationTests.swift
//  ArcanoraTests
//
//  Covers implementation file 12's data-layer requirements: the clarification-card draw
//  never duplicates an already-drawn card and is permanently flagged, a completed
//  Reading's core fields stay byte-identical across a full conversation including a
//  clarification draw (step 5's explicit acceptance criterion), AIConversation/AIMessage
//  persistence is idempotent and append-only, the modal coordinator never grants a second
//  concurrent slot, and the clarification-intent phrase matcher handles both an obvious
//  case and one that shouldn't trigger.
//

import CoreData
import XCTest
@testable import Arcanora

final class AIConversationTests: XCTestCase {
    private var controller: PersistenceController!
    private var context: NSManagedObjectContext!
    private var contentRepository: ContentRepository!
    private var readingRepository: ReadingRepository!
    private var preferencesRepository: PreferencesRepository!
    private var conversationRepository: AIConversationRepository!
    private var deck: Deck!
    private var oneCardSpread: Spread!
    private var pastPresentFutureSpread: Spread!

    override func setUpWithError() throws {
        controller = .inMemory
        context = controller.container.viewContext
        UserDefaults.standard.removeObject(forKey: "arcanora.content.loadedContentVersion")
        try ContentLoader(context: context).loadBundledContentIfNeeded()

        contentRepository = CoreDataContentRepository(context: context)
        readingRepository = CoreDataReadingRepository(context: context)
        let userRepository = CoreDataUserRepository(context: context)
        preferencesRepository = CoreDataPreferencesRepository(context: context, userRepository: userRepository)
        conversationRepository = CoreDataAIConversationRepository(context: context)

        deck = try XCTUnwrap(contentRepository.defaultDeck())
        oneCardSpread = try XCTUnwrap(contentRepository.spread(slug: "one-card"))
        pastPresentFutureSpread = try XCTUnwrap(contentRepository.spread(slug: "past-present-future"))
    }

    private func makeEngine() -> DrawEngine {
        DrawEngine(readingRepository: readingRepository, preferencesRepository: preferencesRepository)
    }

    // MARK: - Clarification draw (step 4)

    func testClarificationCardIsFlaggedAndAppendedWithoutDuplicatingAnExistingCard() throws {
        let engine = makeEngine()
        let reading = try engine.draw(spread: oneCardSpread, deck: deck, question: nil, category: nil)
        let originalCardID = try XCTUnwrap(reading.cards.first?.card?.id)

        let clarification = try engine.drawClarificationCard(into: reading, deck: deck)

        XCTAssertTrue(clarification.isClarification)
        XCTAssertEqual(clarification.positionLabel, "Clarification")
        XCTAssertNotEqual(clarification.card?.id, originalCardID, "a clarification card must never repeat an already-drawn card")
        XCTAssertEqual(reading.cards.count, 2)
        XCTAssertFalse(reading.cards.contains { $0.isClarification && $0.id == reading.cards.first { !$0.isClarification }?.id })
    }

    func testClarificationCardContinuesThePositionIndexSequence() throws {
        let engine = makeEngine()
        let reading = try engine.draw(spread: pastPresentFutureSpread, deck: deck, question: nil, category: nil)
        let maxExistingIndex = reading.cards.map(\.positionIndex).max() ?? -1

        let clarification = try engine.drawClarificationCard(into: reading, deck: deck)

        XCTAssertEqual(clarification.positionIndex, maxExistingIndex + 1)
    }

    func testClarificationCardHonoursTheReadingsOwnReversalSnapshotNotLivePreferences() throws {
        try preferencesRepository.setReversalsEnabled(true)
        let engine = makeEngine()
        let reading = try engine.draw(spread: oneCardSpread, deck: deck, question: nil, category: nil)
        XCTAssertTrue(reading.reversalsEnabledSnapshot)

        // Preference flips after the draw — the clarification must still follow the
        // reading's own frozen snapshot, not this new live value.
        try preferencesRepository.setReversalsEnabled(false)

        var sawReversed = false
        for _ in 0..<20 {
            let clarification = try engine.drawClarificationCard(into: reading, deck: deck)
            if clarification.isReversed { sawReversed = true }
        }
        XCTAssertTrue(sawReversed, "reversalsEnabledSnapshot was true at draw time, so reversed clarifications must still be possible")
    }

    // MARK: - Reading immutability across a full conversation (step 5)

    func testOriginalReadingIsByteIdenticalAfterAFollowUpConversationIncludingAClarificationDraw() throws {
        let engine = makeEngine()
        let reading = try engine.draw(spread: oneCardSpread, deck: deck, question: "What should I focus on?", category: "Career")

        let originalCard = try XCTUnwrap(reading.cards.first)
        let snapshot = (
            id: reading.id, sequenceNumber: reading.sequenceNumber, question: reading.question,
            category: reading.category, drawnAt: reading.drawnAt, completedAt: reading.completedAt,
            cardID: originalCard.id, cardCardID: originalCard.card?.id, positionIndex: originalCard.positionIndex,
            positionLabel: originalCard.positionLabel, isReversed: originalCard.isReversed
        )

        // A full conversation: persist the interpretation as message 1, attach a
        // clarification card, append a follow-up exchange.
        let conversation = try conversationRepository.createConversation(
            for: reading,
            firstMessage: AIMessageDraft(role: .assistant, content: "Interpretation text.", modelTier: "mid", tokenCount: 4)
        )
        try engine.drawClarificationCard(into: reading, deck: deck)
        try conversationRepository.appendMessage(to: conversation, draft: AIMessageDraft(role: .user, content: "What about my career?", modelTier: nil, tokenCount: 3))
        try conversationRepository.appendMessage(to: conversation, draft: AIMessageDraft(role: .assistant, content: "A follow-up reply.", modelTier: "mid", tokenCount: 3))

        XCTAssertEqual(reading.id, snapshot.id)
        XCTAssertEqual(reading.sequenceNumber, snapshot.sequenceNumber)
        XCTAssertEqual(reading.question, snapshot.question)
        XCTAssertEqual(reading.category, snapshot.category)
        XCTAssertEqual(reading.drawnAt, snapshot.drawnAt)
        XCTAssertEqual(reading.completedAt, snapshot.completedAt)

        let stillPresentOriginalCard = try XCTUnwrap(reading.cards.first { $0.id == snapshot.cardID })
        XCTAssertEqual(stillPresentOriginalCard.card?.id, snapshot.cardCardID)
        XCTAssertEqual(stillPresentOriginalCard.positionIndex, snapshot.positionIndex)
        XCTAssertEqual(stillPresentOriginalCard.positionLabel, snapshot.positionLabel)
        XCTAssertEqual(stillPresentOriginalCard.isReversed, snapshot.isReversed)
        XCTAssertEqual(reading.cards.count, 2, "original card + clarification card, and nothing removed")
    }

    func testDirectAttributeMutationOnACompletedReadingStillThrows() throws {
        let engine = makeEngine()
        let reading = try engine.draw(spread: oneCardSpread, deck: deck, question: nil, category: nil)

        reading.question = "A rewritten question"
        XCTAssertThrowsError(try context.save()) { error in
            guard case RepositoryError.immutable(let entity) = error else {
                XCTFail("expected RepositoryError.immutable, got \(error)")
                return
            }
            XCTAssertEqual(entity, "Reading")
        }
    }

    // MARK: - Conversation persistence

    func testCreateConversationIsIdempotentAndSeedsExactlyOneFirstMessage() throws {
        let engine = makeEngine()
        let reading = try engine.draw(spread: oneCardSpread, deck: deck, question: nil, category: nil)
        let draft = AIMessageDraft(role: .assistant, content: "Interpretation.", modelTier: "mid", tokenCount: 2)

        let first = try conversationRepository.createConversation(for: reading, firstMessage: draft)
        let second = try conversationRepository.createConversation(for: reading, firstMessage: draft)

        XCTAssertEqual(first.id, second.id, "a second call must return the existing conversation, never create a duplicate")
        XCTAssertEqual(conversationRepository.messages(in: first).count, 1)
    }

    func testAppendMessageOrdersByCreationAndUpdatesLastMessageAt() throws {
        let engine = makeEngine()
        let reading = try engine.draw(spread: oneCardSpread, deck: deck, question: nil, category: nil)
        let conversation = try conversationRepository.createConversation(
            for: reading,
            firstMessage: AIMessageDraft(role: .assistant, content: "Interpretation.", modelTier: "mid", tokenCount: 2)
        )
        let startedAt = try XCTUnwrap(conversation.lastMessageAt)

        try conversationRepository.appendMessage(to: conversation, draft: AIMessageDraft(role: .user, content: "Question?", modelTier: nil, tokenCount: 2))
        try conversationRepository.appendMessage(to: conversation, draft: AIMessageDraft(role: .assistant, content: "Answer.", modelTier: "mid", tokenCount: 2))

        let messages = conversationRepository.messages(in: conversation)
        XCTAssertEqual(messages.map(\.content), ["Interpretation.", "Question?", "Answer."])
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(conversation.lastMessageAt), startedAt)
    }

    // MARK: - Clarification-intent phrase matching

    func testClarificationIntentDetectorMatchesAnObviousRequest() {
        XCTAssertTrue(ClarificationCardIntentDetector.matches("Can you draw a clarifying card for this?"))
        XCTAssertTrue(ClarificationCardIntentDetector.matches("Pull another card please"))
    }

    func testClarificationIntentDetectorDoesNotMatchAnUnrelatedFollowUp() {
        XCTAssertFalse(ClarificationCardIntentDetector.matches("What does the career section mean for my job search?"))
        XCTAssertFalse(ClarificationCardIntentDetector.matches("Why does this card usually appear reversed?"))
    }

    // MARK: - Modal coordinator (§6.12)

    @MainActor
    func testModalCoordinatorRejectsASecondConcurrentPresentation() {
        let coordinator = ModalCoordinator()
        XCTAssertTrue(coordinator.present(.aiConversation))
        XCTAssertFalse(coordinator.present(.paywall), "a second modal must never be granted while one is active")
        XCTAssertEqual(coordinator.activeModal, .aiConversation)

        coordinator.dismiss(.aiConversation)
        XCTAssertNil(coordinator.activeModal)
        XCTAssertTrue(coordinator.present(.paywall), "the slot must be free again once the active modal is dismissed")
    }

    @MainActor
    func testModalCoordinatorDismissIgnoresAMismatchedToken() {
        let coordinator = ModalCoordinator()
        coordinator.present(.aiConversation)
        coordinator.dismiss(.paywall)
        XCTAssertEqual(coordinator.activeModal, .aiConversation, "dismissing a token that isn't active must not clear a different one")
    }
}
