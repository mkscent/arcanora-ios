//
//  ReadingFlowViewModel.swift
//  Arcanora
//
//  One shared flow for every spread type (§7.4): frame the question → draw → reveal →
//  interpretation → actions. Owns all step-to-step state so nothing is re-fetched or lost
//  crossing steps.
//

import Combine
import CoreData
import Foundation

enum ReadingFlowStep: Equatable {
    case question
    case draw
    case reveal
    case interpretation
}

/// How the flow was entered — determines which parts of step 1 render at all.
enum ReadingFlowEntryContext {
    /// Skips step 1 entirely (no question to frame) and step 2 is a single tap. Never
    /// rate-limited (§13.2).
    case dailyCard
    /// Home's quick actions (One Card / Three Card / Ask Tarot). Step 1 shows, but without
    /// a spread picker — the spread is already decided.
    case presetSpread(Spread)
    /// Entered from the Read tab. Step 1 shows the spread selector too.
    case spreadSelection
    /// Reopens an already-drawn reading's interpretation screen directly — Home's "Continue
    /// reflecting," the Continue row, and Recent reading (§7.3) all resume a reading rather
    /// than starting a new draw. Skips question/draw/reveal entirely.
    case resume(Reading)
    /// File 14's "Read with this card": the card is fixed by the user's choice from the
    /// encyclopedia, not randomly drawn. Step 1 shows like `.presetSpread` (no spread
    /// picker); the draw step calls `DrawEngine.drawSeeded` instead of the random path.
    case seededCard(Card, Spread)
}

struct AIInterpretationViewState: Equatable {
    enum Phase: Equatable {
        case idle
        case streaming
        case complete
        /// Hard 20s timeout or a mid-stream failure — whatever text arrived is retained,
        /// and this is always retry-eligible.
        case timedOut
        /// Blocked before ever starting: offline, or the free-tier allowance is exhausted.
        case unavailable(reason: String)
    }

    var phase: Phase = .idle
    var text: String = ""
    /// True once 8s have passed with zero tokens received (§6.7). Cleared the moment any
    /// text arrives or the phase leaves `.streaming`.
    var showsSlowHint: Bool = false
}

@MainActor
final class ReadingFlowViewModel: ObservableObject {
    @Published private(set) var step: ReadingFlowStep
    @Published var question: String = ""
    @Published var selectedCategory: String?
    @Published var selectedSpread: Spread?
    @Published private(set) var reading: Reading?
    @Published private(set) var orderedReadingCards: [ReadingCard] = []
    @Published private(set) var tappedPositionCount: Int = 0
    @Published private(set) var interpretation = AIInterpretationViewState()
    @Published private(set) var reflectionPrompt: String = ""
    @Published var blockedByAllowance: ReadingAllowanceResult?

    let entryContext: ReadingFlowEntryContext
    let availableSpreads: [Spread]
    /// Same set as onboarding's interests (§7.2).
    let availableCategories = ["Love", "Career", "Personal growth", "Relationships", "Spirituality", "General guidance"]

    private let deck: Deck
    private let drawEngine: DrawEngine
    private let contentRepository: ContentRepository
    private let entitlementGate: ReadingFlowEntitlementGate
    private let aiClient: AIInterpretationClient
    private let contextBuilder: AIContextBuilder
    private let networkStatus: NetworkStatusProviding
    private let aiConversationRepository: AIConversationRepository
    private let aiConversationClient: AIConversationClient
    /// Onboarding's step 5 reading (§7.2) is free for every user and never counts against
    /// any free-tier allowance — every entitlement check in this type short-circuits to
    /// `.allowed` when this is true, rather than file 07 duplicating the gating logic.
    private let isExemptFromAllowance: Bool
    /// Real durations by default (§6.7: 8s slow hint, 20s hard timeout). These are
    /// operational thresholds, not ceremony feel — unlike file 04's reveal timing, tests
    /// are free to shrink them rather than waiting out the real values.
    private let slowHintDelayNanoseconds: UInt64
    private let hardTimeoutNanoseconds: UInt64

    private var interpretationTask: Task<Void, Never>?
    private var firstTokenWatchdog: Task<Void, Never>?
    private var hardTimeoutTask: Task<Void, Never>?

    var showsSpreadSelector: Bool {
        if case .spreadSelection = entryContext { return true }
        return false
    }

    var showsQuestionStep: Bool {
        switch entryContext {
        case .dailyCard, .resume: return false
        case .presetSpread, .spreadSelection, .seededCard: return true
        }
    }

    var isOffline: Bool { !networkStatus.isConnected }

    init(
        entryContext: ReadingFlowEntryContext,
        deck: Deck,
        availableSpreads: [Spread],
        drawEngine: DrawEngine,
        contentRepository: ContentRepository,
        entitlementGate: ReadingFlowEntitlementGate,
        aiClient: AIInterpretationClient,
        contextBuilder: AIContextBuilder,
        networkStatus: NetworkStatusProviding,
        aiConversationRepository: AIConversationRepository,
        aiConversationClient: AIConversationClient,
        isExemptFromAllowance: Bool = false,
        slowHintDelayNanoseconds: UInt64 = 8_000_000_000,
        hardTimeoutNanoseconds: UInt64 = 20_000_000_000
    ) {
        self.entryContext = entryContext
        self.deck = deck
        self.availableSpreads = availableSpreads
        self.drawEngine = drawEngine
        self.contentRepository = contentRepository
        self.entitlementGate = entitlementGate
        self.aiClient = aiClient
        self.contextBuilder = contextBuilder
        self.networkStatus = networkStatus
        self.aiConversationRepository = aiConversationRepository
        self.aiConversationClient = aiConversationClient
        self.isExemptFromAllowance = isExemptFromAllowance
        self.slowHintDelayNanoseconds = slowHintDelayNanoseconds
        self.hardTimeoutNanoseconds = hardTimeoutNanoseconds

        switch entryContext {
        case .dailyCard:
            self.step = .draw
        case .presetSpread(let spread):
            self.selectedSpread = spread
            self.step = .question
        case .spreadSelection:
            self.step = .question
        case .seededCard(_, let spread):
            self.selectedSpread = spread
            self.step = .question
        case .resume(let existingReading):
            self.step = .interpretation
            self.reading = existingReading
            self.orderedReadingCards = existingReading.cards.sorted { $0.positionIndex < $1.positionIndex }
            self.reflectionPrompt = ReflectionPromptStore.randomPrompt() ?? "What does this card ask you to notice?"
            if let id = existingReading.id {
                ViewedReadingStore.markViewed(id)
            }
        }
    }

    // MARK: - Step 1 -> Step 2

    /// The free-tier limit check happens here — at flow entry, before step 2's draw
    /// (implementation file 05 step 9) — never after a card is already showing.
    func confirmQuestionAndProceedToDraw() {
        guard let spread = selectedSpread else { return }
        if !isExemptFromAllowance,
           let blocking = try? entitlementGate.checkSpreadAllowance(cardCount: Int(spread.cardCount), isDailyCard: false),
           case .limitReached = blocking {
            blockedByAllowance = blocking
            return
        }
        step = .draw
    }

    // MARK: - Step 2 — Draw

    /// Multi-card spreads require one tap per position (§7.4); the underlying draw still
    /// happens exactly once, on the first tap, per `DrawEngine`'s spread-atomic API — nothing
    /// is pre-drawn before that first tap.
    func handleDeckTap() {
        switch entryContext {
        case .dailyCard:
            performDailyCardDraw()
        default:
            performSpreadDraw()
        }
    }

    private func performDailyCardDraw() {
        guard let spread = try? contentRepository.spread(slug: "daily-card") else { return }
        guard let outcome = try? drawEngine.drawDailyCard(spread: spread, deck: deck) else { return }

        switch outcome {
        case .newDraw(let newReading):
            applyDrawnReading(newReading)
            step = .reveal
        case .alreadyDrawn(let existingReading):
            // Already revealed (or the app was killed mid-reveal — §8.2): show it directly
            // rather than replaying the ceremony or drawing again.
            applyDrawnReading(existingReading)
            step = .interpretation
            if let id = existingReading.id {
                ViewedReadingStore.markViewed(id)
            }
        }
    }

    private func performSpreadDraw() {
        guard let spread = selectedSpread else { return }
        let cardCount = Int(spread.cardCount)

        if reading == nil {
            let trimmedQuestion = question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : question
            let newReading: Reading?
            if case .seededCard(let card, _) = entryContext {
                // §7.7: a chosen card, not a random draw — distinguished on the record
                // itself (`isSeededCard`) so file 15 never counts it as shuffle evidence.
                newReading = try? drawEngine.drawSeeded(card: card, spread: spread, deck: deck, question: trimmedQuestion, category: selectedCategory)
            } else {
                newReading = try? drawEngine.draw(spread: spread, deck: deck, question: trimmedQuestion, category: selectedCategory)
            }
            guard let newReading else { return }
            applyDrawnReading(newReading)
        }

        tappedPositionCount += 1
        if tappedPositionCount >= cardCount {
            step = .reveal
        }
    }

    private func applyDrawnReading(_ reading: Reading) {
        self.reading = reading
        self.orderedReadingCards = reading.cards.sorted { $0.positionIndex < $1.positionIndex }
    }

    // MARK: - Step 3 — Reveal

    /// Fires at the *first* card's beat 2 — before any card is visible (§6.7's decoupling
    /// rule). A multi-card spread's later cards never fire this again; one interpretation
    /// covers the whole reading, not one per card.
    func handleFirstCardShuffleBegin() {
        guard let reading else { return }
        beginInterpretation(for: reading)
    }

    func handleAllCardsRevealed() {
        reflectionPrompt = ReflectionPromptStore.randomPrompt() ?? "What does this card ask you to notice?"
        step = .interpretation
        if let id = reading?.id {
            ViewedReadingStore.markViewed(id)
        }
    }

    // MARK: - Interpretation streaming (§6.7)

    func beginInterpretation(for reading: Reading) {
        if reflectionPrompt.isEmpty {
            reflectionPrompt = ReflectionPromptStore.randomPrompt() ?? "What does this card ask you to notice?"
        }

        if !isExemptFromAllowance,
           let allowance = try? entitlementGate.checkAIInterpretationAllowance(),
           case .limitReached(let message) = allowance {
            interpretation = AIInterpretationViewState(phase: .unavailable(reason: message))
            return
        }
        guard networkStatus.isConnected else {
            interpretation = AIInterpretationViewState(phase: .unavailable(reason: "You're offline. Interpret this once you're back online."))
            return
        }

        interpretationTask?.cancel()
        firstTokenWatchdog?.cancel()
        hardTimeoutTask?.cancel()
        interpretation = AIInterpretationViewState(phase: .streaming)

        firstTokenWatchdog = Task { [weak self, slowHintDelayNanoseconds] in
            try? await Task.sleep(nanoseconds: slowHintDelayNanoseconds)
            guard !Task.isCancelled, let self else { return }
            guard self.interpretation.phase == .streaming, self.interpretation.text.isEmpty else { return }
            self.interpretation.showsSlowHint = true
        }

        hardTimeoutTask = Task { [weak self, hardTimeoutNanoseconds] in
            try? await Task.sleep(nanoseconds: hardTimeoutNanoseconds)
            guard !Task.isCancelled, let self else { return }
            guard self.interpretation.phase == .streaming else { return }
            self.interpretationTask?.cancel()
            self.interpretation.phase = .timedOut
        }

        interpretationTask = Task { [weak self] in
            guard let self else { return }
            do {
                // File 08's context assembly happens here, at beat 2, before the user has
                // seen anything (§6.7's decoupling rule) — file 10 is the eventual network
                // consumer of the payload this builds.
                let payload = await self.contextBuilder.buildInterpretationPayload(for: reading)
                guard !Task.isCancelled else { return }
                let request = AIInterpretationRequest(reading: reading, payload: payload)
                for try await chunk in self.aiClient.streamInterpretation(request: request) {
                    guard !Task.isCancelled else { return }
                    self.interpretation.text += chunk
                    self.interpretation.showsSlowHint = false
                }
                guard !Task.isCancelled else { return }
                self.interpretation.phase = .complete
            } catch {
                guard !Task.isCancelled, self.interpretation.phase == .streaming else { return }
                self.interpretation.phase = .timedOut
            }
            self.firstTokenWatchdog?.cancel()
            self.hardTimeoutTask?.cancel()
        }
    }

    /// The persistent retry action available on a saved reading (§16.5's offline story) —
    /// same entry point whether the first attempt failed, timed out, or was never tried
    /// because the device was offline at reveal time.
    func retryInterpretation() {
        guard let reading else { return }
        beginInterpretation(for: reading)
    }

    // MARK: - Step 5 — Actions gating

    func followUpAllowance() -> ReadingAllowanceResult {
        guard !isExemptFromAllowance else { return .allowed }
        guard let reading else { return .limitReached(message: "No reading to follow up on yet.") }
        return (try? entitlementGate.checkFollowUpAllowance(for: reading)) ?? .allowed
    }

    /// File 12's entry point — built fresh each time the sheet is presented, seeded with
    /// whatever interpretation text is on screen right now (streaming or complete; the
    /// sheet only ever opens from the Actions step, once there's something to seed with).
    func makeConversationViewModel() -> AIConversationSheetViewModel? {
        guard let reading else { return nil }
        return AIConversationSheetViewModel(
            reading: reading,
            deck: deck,
            initialInterpretationText: interpretation.text,
            contentRepository: contentRepository,
            drawEngine: drawEngine,
            contextBuilder: contextBuilder,
            conversationRepository: aiConversationRepository,
            aiClient: aiConversationClient,
            networkStatus: networkStatus
        )
    }

    // MARK: - Content lookups

    func meaning(for readingCard: ReadingCard) -> CardMeaning? {
        guard let card = readingCard.card, let cardID = card.id, let deckID = deck.id else { return nil }
        return try? contentRepository.cardMeaning(cardID: cardID, deckID: deckID, locale: "en")
    }

    func traditionalMeaningText(for readingCard: ReadingCard) -> String {
        guard let meaning = meaning(for: readingCard) else { return "" }
        return (readingCard.isReversed ? meaning.reversedMeaning : meaning.uprightMeaning) ?? ""
    }

    func revealContent(for readingCard: ReadingCard) -> RevealSequenceView.CardContent {
        RevealSequenceView.CardContent(
            artwork: CardArtworkResolver.image(assetName: readingCard.card?.imageAssetName),
            name: readingCard.card?.name ?? "",
            isReversed: readingCard.isReversed,
            traditionalMeaning: traditionalMeaningText(for: readingCard)
        )
    }
}
