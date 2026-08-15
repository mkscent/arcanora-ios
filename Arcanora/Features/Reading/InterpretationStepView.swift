//
//  InterpretationStepView.swift
//  Arcanora
//
//  §7.4 steps 4–5 (one screen): pinned artwork → traditional meaning (local, instant,
//  zero network dependency) → "For your question" (streamed AI) → "A reflection" →
//  actions. File 12 (AI conversation), file 13 (journal composer) and file 20 (share)
//  don't exist yet — this view only renders their entry points, via optional closures with
//  a built-in placeholder fallback so tapping them is never a silent no-op.
//
//  Deliberate omissions (§7.4 — do not "fix" these back in): no draw-again control
//  anywhere on this screen, and no rating/feedback prompt. New readings start fresh from
//  Read or Home; feedback lives in the journal entry view, a day later.
//

import SwiftUI

struct InterpretationStepView: View {
    @ObservedObject var viewModel: ReadingFlowViewModel
    /// Passes the reading and the reflection prompt currently on screen — file 13's
    /// composer shows that prompt as context above the note field, so this view is what
    /// has to supply it (it's transient `ReadingFlowViewModel` state, not persisted).
    var onSaveToJournal: ((Reading, String) -> Void)?
    var onAskFollowUp: (() -> Void)?
    var onPaywallTriggered: ((String) -> Void)?

    @State private var enlargedCard: ReadingCard?
    @State private var placeholderSheetMessage: String?
    @State private var followUpBlockedMessage: String?
    @State private var shareCardViewModel: ShareCardViewModel?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.space32) {
                artworkRow
                if viewModel.orderedReadingCards.count == 1 {
                    cardIdentitySection
                }
                meaningSection
                if viewModel.orderedReadingCards.count == 1 {
                    quickQuestionChips
                }
                aiSection
                reflectionSection
                actionsSection
            }
            .padding(Spacing.screenMargin)
        }
        .screenBackdrop()
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(headerOverline)
                    .overlineStyle()
                    .foregroundStyle(Color.textTertiary)
            }
        }
        .fullScreenCover(item: $enlargedCard) { card in
            enlargedArtwork(for: card)
        }
        .sheet(item: Binding(
            get: { placeholderSheetMessage.map(PlaceholderSheetItem.init) },
            set: { placeholderSheetMessage = $0?.message }
        )) { item in
            PlaceholderSheetView(message: item.message)
        }
        .sheet(item: $shareCardViewModel) { shareCardViewModel in
            ShareCardView(viewModel: shareCardViewModel)
        }
        .sheet(item: $viewModel.consentPromptRequest) { request in
            AIConsentPromptView(
                request: request,
                onRespond: { history, journal in
                    viewModel.respondToConsentPrompt(historyGranted: history, journalGranted: journal)
                },
                onDismiss: { viewModel.dismissConsentPrompt() }
            )
        }
        .alert(
            "Follow-up unavailable",
            isPresented: Binding(get: { followUpBlockedMessage != nil }, set: { if !$0 { followUpBlockedMessage = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(followUpBlockedMessage ?? "")
        }
    }

    // MARK: - Artwork

    private var artworkRow: some View {
        HStack(spacing: Spacing.space12) {
            ForEach(viewModel.orderedReadingCards, id: \.id) { card in
                Button {
                    enlargedCard = card
                } label: {
                    CardFaceView(
                        artwork: CardArtworkResolver.image(assetName: card.card?.imageAssetName),
                        isReversed: card.isReversed,
                        name: card.card?.name,
                        artworkDescription: viewModel.meaning(for: card)?.artworkDescription
                    )
                }
                .buttonStyle(.plain)
                .accessibilityHint("Double tap to view full size")
            }
        }
    }

    private func enlargedArtwork(for card: ReadingCard) -> some View {
        ZStack {
            Color.surfaceVoid.ignoresSafeArea()
            VStack(spacing: Spacing.space24) {
                Spacer()
                CardFaceView(
                    artwork: CardArtworkResolver.image(assetName: card.card?.imageAssetName),
                    isReversed: card.isReversed,
                    name: card.card?.name,
                    artworkDescription: viewModel.meaning(for: card)?.artworkDescription
                )
                .padding(.horizontal, Spacing.ritualMargin)
                Spacer()
                TextButton(title: "Close") { enlargedCard = nil }
            }
        }
    }

    // MARK: - Header / card identity (single-card layout, screens.png panel 03)

    private var headerOverline: String {
        let spreadLabel = viewModel.orderedReadingCards.count > 1 ? "\(viewModel.orderedReadingCards.count) card" : "Single card"
        let whenLabel: String
        if case .dailyCard = viewModel.entryContext {
            whenLabel = "Today"
        } else if let drawnAt = viewModel.reading?.drawnAt {
            whenLabel = Self.relativeDateText(for: drawnAt)
        } else {
            whenLabel = "Today"
        }
        return "\(spreadLabel) · \(whenLabel)"
    }

    private static func relativeDateText(for date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "Today" }
        if calendar.isDateInYesterday(date) { return "Yesterday" }
        let formatter = DateFormatter()
        formatter.dateFormat = "d MMM"
        return formatter.string(from: date)
    }

    @ViewBuilder
    private var cardIdentitySection: some View {
        if let card = viewModel.orderedReadingCards.first {
            VStack(alignment: .leading, spacing: Spacing.space4) {
                Text(card.card?.name ?? "")
                    .font(.title1)
                    .fontWeight(.bold)
                    .foregroundStyle(Color.textPrimary)
                if let arcanaLabel = card.card?.arcanaLabel {
                    Text("\(arcanaLabel) · \(card.isReversed ? "Reversed" : "Upright")")
                        .overlineStyle()
                        .foregroundStyle(Color.textTertiary)
                }
            }
        }
    }

    // MARK: - Traditional meaning (local, instant, zero network dependency)

    private var meaningSection: some View {
        VStack(alignment: .leading, spacing: Spacing.space16) {
            HStack(spacing: Spacing.space4) {
                Image(systemName: "sparkles")
                Text("Your reading")
            }
            .overlineStyle()
            .foregroundStyle(Color.accentGoldText)

            ForEach(viewModel.orderedReadingCards, id: \.id) { card in
                VStack(alignment: .leading, spacing: Spacing.space8) {
                    if viewModel.orderedReadingCards.count > 1 {
                        Text(card.positionLabel ?? "")
                            .overlineStyle()
                            .foregroundStyle(Color.textTertiary)
                        Text(card.card?.name ?? "")
                            .font(.bodyUI)
                            .fontWeight(.bold)
                            .foregroundStyle(Color.textPrimary)
                    }
                    Text(viewModel.traditionalMeaningText(for: card))
                        .font(.bodyRead)
                        .lineSpacing(LineSpacing.bodyRead)
                        .foregroundStyle(Color.textPrimary)
                }
            }
        }
        .padding(Spacing.space16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(fallback: Color.surfaceOption, in: RoundedRectangle(cornerRadius: Geometry.optionRowRadius, style: .continuous))
    }

    // MARK: - Quick-question chips (single card only — feed the same follow-up entry point)

    private var quickQuestionChips: some View {
        glassGroup {
            HStack(spacing: Spacing.space8) {
                quickQuestionChip(title: "Why this card?")
                quickQuestionChip(title: "What do I do today?")
                quickQuestionChip(title: "Ask my own") {
                    handleAskFollowUpTapped()
                }
            }
        }
    }

    private func quickQuestionChip(title: String, action: (() -> Void)? = nil) -> some View {
        Button {
            (action ?? { handleAskFollowUpTapped() })()
        } label: {
            Text(title)
                .font(.caption)
                .foregroundStyle(Color.textPrimary)
                .padding(.horizontal, Spacing.space16)
                .frame(minHeight: Geometry.minTouchTarget)
                .glassSurface(fallback: Color.surfaceCard, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.surfaceHairline, lineWidth: 0.5))
        }
        .buttonStyle(.plain)
        .disabled(viewModel.isOffline)
    }

    // MARK: - "For your question" (streamed AI)

    @ViewBuilder
    private var aiSection: some View {
        VStack(alignment: .leading, spacing: Spacing.space12) {
            Text("For your question")
                .overlineStyle()
                .foregroundStyle(Color.textTertiary)

            switch viewModel.interpretation.phase {
            case .idle:
                interpretAction(title: "Interpret this")

            case .streaming:
                VStack(alignment: .leading, spacing: Spacing.space8) {
                    if viewModel.interpretation.text.isEmpty {
                        Text("Writing…")
                            .font(.bodyRead)
                            .foregroundStyle(Color.textTertiary)
                    } else {
                        Text(viewModel.interpretation.text + "▍")
                            .font(.bodyRead)
                            .foregroundStyle(Color.textPrimary)
                    }
                    if viewModel.interpretation.showsSlowHint {
                        TextButton(title: "Taking longer than usual — retry?") {
                            viewModel.retryInterpretation()
                        }
                    }
                }

            case .complete:
                Text(viewModel.interpretation.text)
                    .font(.bodyRead)
                    .foregroundStyle(Color.textPrimary)

            case .timedOut:
                VStack(alignment: .leading, spacing: Spacing.space8) {
                    if !viewModel.interpretation.text.isEmpty {
                        Text(viewModel.interpretation.text)
                            .font(.bodyRead)
                            .foregroundStyle(Color.textPrimary)
                    }
                    interpretAction(title: "Interpret this for me")
                }

            case .unavailable(let reason):
                VStack(alignment: .leading, spacing: Spacing.space8) {
                    Text(reason)
                        .font(.caption)
                        .foregroundStyle(Color.textTertiary)
                    // Persistent even while offline (§16.5) — this is the re-entry point
                    // for use after reconnection, so it is never hidden or disabled.
                    interpretAction(title: "Interpret this")
                }
            }
        }
    }

    private func interpretAction(title: String) -> some View {
        TextButton(title: title) {
            guard let reading = viewModel.reading else { return }
            viewModel.beginInterpretation(for: reading)
        }
    }

    // MARK: - "A reflection"

    private var reflectionSection: some View {
        VStack(alignment: .leading, spacing: Spacing.space8) {
            Text("A reflection")
                .overlineStyle()
                .foregroundStyle(Color.textTertiary)
            Text(viewModel.reflectionPrompt)
                .font(.bodyRead)
                .italic()
                .foregroundStyle(Color.textSecondary)
        }
    }

    // MARK: - Actions

    private var actionsSection: some View {
        VStack(spacing: Spacing.space12) {
            if viewModel.orderedReadingCards.count == 1 {
                // Quick-question chips already surface the "ask a follow-up" entry point for a
                // single-card reading (screens.png panel 03), so the pinned actions are just
                // save + share here.
                HStack(spacing: Spacing.space12) {
                    PrimaryButton(title: "Save to journal", action: saveToJournal)
                    shareIconButton
                }
            } else {
                PrimaryButton(title: "Save to journal", action: saveToJournal)

                VStack(spacing: Spacing.space4) {
                    SecondaryButton(title: "Ask a follow-up") {
                        handleAskFollowUpTapped()
                    }
                    .disabled(viewModel.isOffline)

                    if viewModel.isOffline {
                        Text("Follow-up needs a connection.")
                            .font(.caption)
                            .foregroundStyle(Color.textTertiary)
                    }
                }

                TextButton(title: "Share") {
                    handleShareTapped()
                }
            }
        }
    }

    private func saveToJournal() {
        guard let onSaveToJournal, let reading = viewModel.reading else {
            placeholderSheetMessage = "The journal composer is coming in a future update."
            return
        }
        onSaveToJournal(reading, viewModel.reflectionPrompt)
    }

    private var shareIconButton: some View {
        Button(action: handleShareTapped) {
            Image(systemName: "square.and.arrow.up")
                .font(.title2)
                .foregroundStyle(Color.textPrimary)
                .frame(width: 52, height: 52)
                .glassSurface(fallback: Color.surfaceCard, in: Circle())
                .overlay(Circle().strokeBorder(Color.surfaceHairline, lineWidth: 0.5))
        }
        .buttonStyle(.plain)
    }

    private func handleAskFollowUpTapped() {
        guard !viewModel.isOffline else { return }
        switch viewModel.followUpAllowance() {
        case .allowed:
            guard let onAskFollowUp else {
                placeholderSheetMessage = "AI conversation is coming in a future update."
                return
            }
            onAskFollowUp()
        case .limitReached(let message):
            if let onPaywallTriggered {
                onPaywallTriggered(message)
            } else {
                followUpBlockedMessage = message
            }
        }
    }

    /// File 20 step 7: gates the share *action* itself — a free-tier tap never reaches
    /// the share sheet, it opens the paywall naming the locked feature instead.
    private func handleShareTapped() {
        switch viewModel.shareAllowance() {
        case .allowed:
            shareCardViewModel = viewModel.makeShareCardViewModel()
        case .limitReached(let message):
            if let onPaywallTriggered {
                onPaywallTriggered(message)
            } else {
                followUpBlockedMessage = message
            }
        }
    }
}

private struct PlaceholderSheetItem: Identifiable {
    let message: String
    var id: String { message }
}

private struct PlaceholderSheetView: View {
    let message: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: Spacing.space24) {
            Text(message)
                .font(.bodyRead)
                .foregroundStyle(Color.textSecondary)
                .multilineTextAlignment(.center)
            SecondaryButton(title: "Close") { dismiss() }
        }
        .padding(Spacing.screenMargin)
        .presentationDetents([.medium])
        .background(Color.surfaceRaised)
    }
}
