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
                meaningSection
                aiSection
                reflectionSection
                actionsSection
            }
            .padding(Spacing.screenMargin)
        }
        .background(Color.surfaceVoid)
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

    // MARK: - Traditional meaning (local, instant, zero network dependency)

    private var meaningSection: some View {
        ForEach(viewModel.orderedReadingCards, id: \.id) { card in
            VStack(alignment: .leading, spacing: Spacing.space12) {
                if viewModel.orderedReadingCards.count > 1 {
                    Text(card.positionLabel ?? "")
                        .overlineStyle()
                        .foregroundStyle(Color.textTertiary)
                }
                InterpretationBlockShell(label: card.card?.name) {
                    Text(viewModel.traditionalMeaningText(for: card))
                }
            }
        }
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
            PrimaryButton(title: "Save to journal") {
                guard let onSaveToJournal, let reading = viewModel.reading else {
                    placeholderSheetMessage = "The journal composer is coming in a future update."
                    return
                }
                onSaveToJournal(reading, viewModel.reflectionPrompt)
            }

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
