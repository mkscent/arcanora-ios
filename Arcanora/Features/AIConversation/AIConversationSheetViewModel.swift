//
//  AIConversationSheetViewModel.swift
//  Arcanora
//
//  §7.5. Owns transcript state, the clarification-card flow, and persistence — the sheet
//  itself (`AIConversationSheet`) only renders what this publishes. One instance per
//  presentation of the sheet, built fresh by `ReadingFlowViewModel.makeConversationViewModel()`.
//

import Combine
import CoreData
import Foundation

struct ClarificationCardPresentation: Identifiable {
    let id = UUID()
    let readingCard: ReadingCard
    let content: RevealSequenceView.CardContent
}

@MainActor
final class AIConversationSheetViewModel: ObservableObject, Identifiable {
    let id: UUID

    @Published private(set) var messages: [ConversationMessage] = []
    /// Up to 2 AI-suggested chips (step 3) plus the always-available, client-owned "Draw a
    /// clarifying card" chip — see `chips` below, which is what the view actually renders.
    @Published private(set) var suggestedChips: [String] = []
    @Published var draftText: String = ""
    @Published private(set) var isSending = false
    @Published private(set) var isDrawingClarificationCard = false
    @Published var pendingClarificationCard: ClarificationCardPresentation?
    /// Set only by a mid-conversation `.paywall` event (the premium soft ceiling never
    /// reaches here — file 10's contract silently downgrades instead). `nil` means the
    /// input is enabled; a non-nil value both disables it and states why (step 8 — never a
    /// silent disable).
    @Published private(set) var pausedReason: String?
    @Published var errorMessage: String?

    let reading: Reading

    private let deck: Deck
    private let initialInterpretationText: String
    private let contentRepository: ContentRepository
    private let drawEngine: DrawEngine
    private let contextBuilder: AIContextBuilder
    private let conversationRepository: AIConversationRepository
    private let aiClient: AIConversationClient
    private let networkStatus: NetworkStatusProviding

    private var conversation: AIConversation?

    var isOffline: Bool { !networkStatus.isConnected }
    var isInputDisabled: Bool { isOffline || pausedReason != nil || isSending || isDrawingClarificationCard }
    /// Chip 1 is always "Draw a clarifying card" (client-owned, not counted against the
    /// AI-generated 3 — see `AIConversationClient.suggestedFollowUpChips`'s doc comment);
    /// up to 2 more come from the gateway, for 3 total (step 3's "up to 3").
    var chips: [String] { [Self.clarificationChipTitle] + suggestedChips }

    static let clarificationChipTitle = "Draw a clarifying card"

    init(
        reading: Reading,
        deck: Deck,
        initialInterpretationText: String,
        contentRepository: ContentRepository,
        drawEngine: DrawEngine,
        contextBuilder: AIContextBuilder,
        conversationRepository: AIConversationRepository,
        aiClient: AIConversationClient,
        networkStatus: NetworkStatusProviding
    ) {
        self.id = reading.id ?? UUID()
        self.reading = reading
        self.deck = deck
        self.initialInterpretationText = initialInterpretationText
        self.contentRepository = contentRepository
        self.drawEngine = drawEngine
        self.contextBuilder = contextBuilder
        self.conversationRepository = conversationRepository
        self.aiClient = aiClient
        self.networkStatus = networkStatus
    }

    // MARK: - Lifecycle

    func loadOrCreateConversation() {
        do {
            let firstMessage = AIMessageDraft(
                role: .assistant,
                content: initialInterpretationText,
                modelTier: nil,
                tokenCount: Self.estimatedTokenCount(initialInterpretationText)
            )
            let created = try conversationRepository.createConversation(for: reading, firstMessage: firstMessage)
            conversation = created
            // The seeded interpretation is message 1 — never re-shown inside the sheet,
            // since it's already visible on the screen the sheet is presented over (§7.5
            // step 2's "visually continuous with the interpretation block above").
            messages = conversationRepository.messages(in: created).dropFirst().map { Self.conversationMessage(from: $0) }
        } catch {
            conversation = nil
            messages = []
        }

        Task { [weak self] in
            guard let self else { return }
            let chips = (try? await self.aiClient.suggestedFollowUpChips(
                for: self.reading,
                interpretationText: self.initialInterpretationText
            )) ?? []
            self.suggestedChips = Array(chips.prefix(2))
        }
    }

    // MARK: - Sending a follow-up

    func sendMessage() {
        let text = draftText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isInputDisabled else { return }
        draftText = ""
        errorMessage = nil
        appendAndPersist(role: .user, content: text)

        if ClarificationCardIntentDetector.matches(text) {
            Task { [weak self] in await self?.drawClarificationCard() }
        } else {
            Task { [weak self] in await self?.streamFollowUp(userText: text) }
        }
    }

    func handleChipTapped(_ chip: String) {
        guard !isInputDisabled else { return }
        if chip == Self.clarificationChipTitle {
            appendAndPersist(role: .user, content: chip)
            Task { [weak self] in await self?.drawClarificationCard() }
        } else {
            draftText = chip
            sendMessage()
        }
    }

    private func streamFollowUp(userText: String) async {
        guard !isOffline else { return }
        isSending = true
        defer { isSending = false }

        let placeholderID = UUID()
        messages.append(ConversationMessage(id: placeholderID, role: .assistant, content: "", createdAt: Date()))

        var assistantText = ""
        do {
            let payload = await contextBuilder.buildInterpretationPayload(for: reading)
            let request = AIFollowUpRequest(reading: reading, payload: payload, priorMessages: messages, userMessage: userText)

            for try await event in aiClient.streamFollowUp(request: request) {
                switch event {
                case .token(let chunk):
                    assistantText += chunk
                    updateMessage(id: placeholderID, content: assistantText)
                case .done:
                    break
                case .suppressed(let supportMessage, _):
                    assistantText = supportMessage
                    updateMessage(id: placeholderID, content: assistantText)
                case .paywall(let message):
                    removeMessage(id: placeholderID)
                    pausedReason = message
                    return
                }
            }
        } catch {
            removeMessage(id: placeholderID)
            errorMessage = "That didn't go through. Try again?"
            return
        }

        guard !assistantText.isEmpty else {
            removeMessage(id: placeholderID)
            errorMessage = "That didn't go through. Try again?"
            return
        }
        persist(role: .assistant, content: assistantText)
    }

    // MARK: - Clarification card (step 4)

    func drawClarificationCard() async {
        guard !isDrawingClarificationCard else { return }
        isDrawingClarificationCard = true
        defer { isDrawingClarificationCard = false }

        do {
            let readingCard = try drawEngine.drawClarificationCard(into: reading, deck: deck)
            pendingClarificationCard = ClarificationCardPresentation(
                readingCard: readingCard,
                content: revealContent(for: readingCard)
            )
        } catch {
            errorMessage = "Couldn't draw a clarifying card right now."
        }
    }

    /// Called by the view once `RevealSequenceView`'s full ceremony finishes — the
    /// transcript note is only appended after the user has actually seen the reveal, not
    /// the instant the card is drawn (which already happened, and is already persisted,
    /// the moment `drawClarificationCard()` returned).
    func handleClarificationRevealComplete() {
        guard let pending = pendingClarificationCard else { return }
        let name = pending.readingCard.card?.name ?? "A card"
        let orientation = pending.readingCard.isReversed ? "reversed" : "upright"
        appendAndPersist(role: .system, content: "Clarification: \(name) (\(orientation)).")
        pendingClarificationCard = nil
    }

    private func revealContent(for readingCard: ReadingCard) -> RevealSequenceView.CardContent {
        RevealSequenceView.CardContent(
            artwork: CardArtworkResolver.image(assetName: readingCard.card?.imageAssetName),
            name: readingCard.card?.name ?? "",
            isReversed: readingCard.isReversed,
            traditionalMeaning: traditionalMeaningText(for: readingCard),
            artworkDescription: meaning(for: readingCard)?.artworkDescription
        )
    }

    private func meaning(for readingCard: ReadingCard) -> CardMeaning? {
        guard let card = readingCard.card, let cardID = card.id, let deckID = deck.id else { return nil }
        return try? contentRepository.cardMeaning(cardID: cardID, deckID: deckID, locale: "en")
    }

    private func traditionalMeaningText(for readingCard: ReadingCard) -> String {
        guard let meaning = meaning(for: readingCard) else { return "" }
        return (readingCard.isReversed ? meaning.reversedMeaning : meaning.uprightMeaning) ?? ""
    }

    // MARK: - Local + persisted message bookkeeping

    @discardableResult
    private func appendAndPersist(role: AIMessageRole, content: String) -> ConversationMessage {
        let message = ConversationMessage(id: UUID(), role: role, content: content, createdAt: Date())
        messages.append(message)
        persist(role: role, content: content)
        return message
    }

    private func persist(role: AIMessageRole, content: String) {
        guard let conversation = conversation ?? (try? conversationRepository.conversation(for: reading)) else { return }
        self.conversation = conversation
        // A failed write leaves the transcript intact for this session even though it
        // won't survive reopening the reading later — persistence is best-effort here,
        // never something that blocks the visible conversation.
        try? conversationRepository.appendMessage(
            to: conversation,
            draft: AIMessageDraft(role: role, content: content, modelTier: nil, tokenCount: Self.estimatedTokenCount(content))
        )
    }

    private func updateMessage(id: UUID, content: String) {
        guard let index = messages.firstIndex(where: { $0.id == id }) else { return }
        messages[index].content = content
    }

    private func removeMessage(id: UUID) {
        messages.removeAll { $0.id == id }
    }

    private static func estimatedTokenCount(_ text: String) -> Int {
        max(1, text.count / 4)
    }

    private static func conversationMessage(from message: AIMessage) -> ConversationMessage {
        ConversationMessage(
            id: message.id ?? UUID(),
            role: message.role.flatMap(AIMessageRole.init(rawValue:)) ?? .assistant,
            content: message.content ?? "",
            createdAt: message.createdAt ?? .distantPast
        )
    }
}
