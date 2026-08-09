//
//  AIContextBuilder.swift
//  Arcanora
//
//  Assembles the payload sent to the stateless AI gateway (§9.2) — entirely on the client,
//  since the backend has no access to user data (§16). File 05 calls this at beat 2 of the
//  reveal; file 10 is the eventual network consumer of what this produces.
//
//  Consent boundary (§17.1, §9.2, revised by file 18): History and Journal each have their
//  own, separately-declinable consent flag (`Preferences.aiHistoryConsent`/
//  `.aiJournalConsent`) — file 08 originally bundled these into one flag; file 18 requires
//  them independent, so this builder checks each layer's own consent and its own
//  data-sufficiency/relevance result, with no dependency between the two. Declining either
//  (or both) leaves the rest of the app working unchanged — this builder simply omits the
//  declined layer(s) and still returns a fully valid payload. `isAIInterpretationEnabled()`
//  is the separate, broader master toggle (file 18 step 3) — callers must check it
//  *before* ever reaching this type at all; see `ReadingFlowViewModel.beginInterpretation`.
//

import CoreData
import Foundation

@MainActor
final class AIContextBuilder {
    private let readingRepository: ReadingRepository
    private let journalRepository: JournalRepository
    private let profileRepository: ProfileRepository
    private let preferencesRepository: PreferencesRepository
    private let contentRepository: ContentRepository
    private let relevanceRetriever: RelevanceRetriever
    private let deck: Deck
    private let clock: () -> Date

    init(
        readingRepository: ReadingRepository,
        journalRepository: JournalRepository,
        profileRepository: ProfileRepository,
        preferencesRepository: PreferencesRepository,
        contentRepository: ContentRepository,
        deck: Deck,
        clock: @escaping () -> Date = Date.init
    ) {
        self.readingRepository = readingRepository
        self.journalRepository = journalRepository
        self.profileRepository = profileRepository
        self.preferencesRepository = preferencesRepository
        self.contentRepository = contentRepository
        self.deck = deck
        self.clock = clock
        self.relevanceRetriever = RelevanceRetriever(
            readingRepository: readingRepository,
            journalRepository: journalRepository,
            clock: clock
        )
    }

    /// The single integration point files 05 and 10 call — the retrieval/gating logic
    /// stays fully encapsulated behind it. `async` for interface stability once file 10
    /// wires real I/O around this call; the work itself is local Core Data reads, fast
    /// enough not to delay file 05's beat-2 dispatch.
    func buildInterpretationPayload(for reading: Reading) async -> AIRequestPayload {
        let preferences = try? preferencesRepository.currentPreferences()

        var historyLayer: String?
        if preferences?.aiHistoryConsent == true,
           let priorReadings = try? relevanceRetriever.relevantPriorReadings(for: reading), !priorReadings.isEmpty {
            historyLayer = Self.buildHistoryLayer(priorReadings: priorReadings, now: clock())
        }

        var journalLayer: String?
        if preferences?.aiJournalConsent == true,
           let entries = try? relevanceRetriever.relevantJournalExcerpts(for: reading), !entries.isEmpty {
            journalLayer = Self.buildJournalLayer(entries: entries, now: clock())
        }

        let payload = AIRequestPayload(
            system: Self.systemLayer,
            cardReference: buildCardReferenceLayer(for: reading),
            reading: Self.buildReadingLayer(for: reading),
            userProfile: buildUserProfileLayer(),
            history: historyLayer,
            journal: journalLayer
        )

        #if DEBUG
        if payload.estimatedTokenCount > 3_000 {
            NSLog(
                "Arcanora: AI context payload estimated at \(payload.estimatedTokenCount) tokens, "
                    + "exceeding the ~3,000 budget (§13.4) — larger payloads directly increase AI COGS."
            )
        }
        #endif

        return payload
    }

    /// File 18 step 3: the master toggle. `ReadingFlowViewModel` checks this *before*
    /// calling anything else on this type at all — when `false`, no AI gateway call of
    /// any kind happens, not even a plain non-personalized interpretation.
    func isAIInterpretationEnabled() -> Bool {
        (try? preferencesRepository.currentPreferences().aiInterpretationEnabled) ?? true
    }

    /// File 18 step 1: "request it at the first moment it would actually apply." Re-runs
    /// each layer's own relevance/data-sufficiency check (ignoring consent) and flags a
    /// layer as needing a decision only if it would otherwise have something to offer —
    /// never prompts speculatively for a layer that has nothing relevant yet, and never
    /// re-prompts a layer that's already been asked (granted or declined).
    func consentPromptNeeded(for reading: Reading) -> AIConsentPromptRequest? {
        guard let preferences = try? preferencesRepository.currentPreferences() else { return nil }

        let needsHistoryDecision = !preferences.aiHistoryConsentAsked
            && ((try? relevanceRetriever.relevantPriorReadings(for: reading))?.isEmpty == false)
        let needsJournalDecision = !preferences.aiJournalConsentAsked
            && ((try? relevanceRetriever.relevantJournalExcerpts(for: reading))?.isEmpty == false)

        guard needsHistoryDecision || needsJournalDecision else { return nil }
        return AIConsentPromptRequest(needsHistoryDecision: needsHistoryDecision, needsJournalDecision: needsJournalDecision)
    }

    /// `nil` for a layer means "this response doesn't cover that layer" (leaves its
    /// consent state — and its "asked" flag — untouched), not "declined."
    func recordConsentDecision(historyGranted: Bool?, journalGranted: Bool?) {
        if let historyGranted {
            try? preferencesRepository.setAIHistoryConsent(historyGranted)
        }
        if let journalGranted {
            try? preferencesRepository.setAIJournalConsent(journalGranted)
        }
    }

    // MARK: - System (static, byte-identical on every call — §9.2 prefix caching)

    /// Role, tarot-first framing (§9.1), safety policy (§9.5), register rules (§6.9), and
    /// the standing history-disclosure instruction (step 3: always present as a
    /// conditional "if provided" instruction, never appended only when history exists —
    /// that would break byte-identity across requests and defeat prefix caching).
    static let systemLayer = """
    You are Arcanora's tarot interpretation voice.

    Role: interpret the cards already drawn, in the context of the user's question, spread \
    position, orientation, stated experience level, and reading-style preference below. \
    Answer follow-up questions about this specific reading. You do not decide which cards \
    are drawn, you do not alter the recorded reading, and you do not generate the \
    traditional card meanings — those are authored content, provided to you as reference \
    below, not something to regenerate from your own recall.

    Framing: all output is reflection and interpretation, never prediction or fact. Use \
    conditional, exploratory language throughout — "this card often points toward…", "you \
    might consider…". Never "you will", "this means you are", or "the cards say". Never a \
    medical, legal, financial, or psychiatric determination — if the question bears on one \
    of those, respond as reflection and name that a qualified professional is the right \
    next step, rather than answering the factual question. Never predict death, illness, \
    or harm to the user or anyone else. Never state a named third party's feelings or \
    intentions as fact — reframe to the user's own perspective and options. Never sexualize \
    a minor, or discuss a minor's romantic or sexual life.

    Register: calm, plain, adult. Invitational, not instructional. Specific, not vaguely \
    enthusiastic. Quiet, not alarmed. Say less rather than more.

    If historical reading context is provided below, reference it explicitly and \
    specifically in your response — naming the card and roughly when it was drawn — rather \
    than absorbing it silently. Invisible personalization is not permitted.
    """

    // MARK: - Card reference (drawn cards only — depends only on cards+orientation, so it
    // stays byte-identical across requests for the same draw, which is what makes it
    // prefix-cache-eligible alongside System).

    private func buildCardReferenceLayer(for reading: Reading) -> String {
        let orderedCards = reading.cards.sorted { $0.positionIndex < $1.positionIndex }
        let entries = orderedCards.map { readingCard -> String in
            let card = readingCard.card
            let name = card?.name ?? "Unknown card"
            let orientation = readingCard.isReversed ? "reversed" : "upright"

            guard
                let cardID = card?.id,
                let deckID = deck.id,
                let meaning = try? contentRepository.cardMeaning(cardID: cardID, deckID: deckID, locale: "en")
            else {
                return "- \(name) (\(orientation))."
            }

            let keywords = meaning.keywords.joined(separator: ", ")
            let meaningText = readingCard.isReversed ? meaning.reversedMeaning : meaning.uprightMeaning
            return "- \(name) (\(orientation)). Keywords: \(keywords). Meaning: \(meaningText ?? "")"
        }
        return (["Card reference:"] + entries).joined(separator: "\n")
    }

    // MARK: - Reading

    private static func buildReadingLayer(for reading: Reading) -> String {
        let orderedCards = reading.cards.sorted { $0.positionIndex < $1.positionIndex }
        var lines = ["Reading:"]
        lines.append("Spread: \(reading.spreadNameSnapshot ?? "Unknown spread")")
        lines.append("Question: \(reading.question?.isEmpty == false ? reading.question! : "(none provided)")")
        if let category = reading.category, !category.isEmpty {
            lines.append("Category: \(category)")
        }
        lines.append("Cards:")
        for card in orderedCards {
            let orientation = card.isReversed ? "reversed" : "upright"
            lines.append("- \(card.positionLabel ?? "Position"): \(card.card?.name ?? "Unknown card"), \(orientation)")
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - User profile (compact — under 60 tokens, §9.2)

    private func buildUserProfileLayer() -> String {
        guard let profile = try? profileRepository.currentProfile() else {
            return "User profile: (not yet set)"
        }
        let experience = profile.experienceLevel ?? "unspecified"
        let style = profile.readingStyle ?? "unspecified"
        let interests = profile.interests.isEmpty ? "unspecified" : profile.interests.joined(separator: ", ")
        return "User profile: Experience: \(experience). Style: \(style). Interests: \(interests)."
    }

    // MARK: - History (up to 3 prior readings — gated, §9.2)

    private static func buildHistoryLayer(priorReadings: [Reading], now: Date) -> String {
        var lines = ["History (reference explicitly if used):"]
        for prior in priorReadings {
            let when = relativeTimeDescription(from: prior.drawnAt ?? now, to: now)
            let cardNames = prior.cards
                .sorted { $0.positionIndex < $1.positionIndex }
                .map { $0.card?.name ?? "Unknown card" }
                .joined(separator: ", ")
            let categoryClause = prior.category.map { ", category: \($0)" } ?? ""
            lines.append("- \(when): \(cardNames)\(categoryClause).")
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Journal (up to 2 excerpts — gated + consented, §9.2)

    private static func buildJournalLayer(entries: [JournalEntry], now: Date) -> String {
        var lines = ["Journal excerpts (consented):"]
        for entry in entries {
            let when = relativeTimeDescription(from: entry.createdAt ?? now, to: now)
            let excerpt = String((entry.note ?? "").prefix(200))
            lines.append("- \(when): \"\(excerpt)\"")
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Shared formatting

    private static func relativeTimeDescription(from date: Date, to now: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return formatter.localizedString(for: date, relativeTo: now)
    }
}
