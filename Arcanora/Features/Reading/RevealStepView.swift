//
//  RevealStepView.swift
//  Arcanora
//
//  §7.4 step 3. Uses `RevealSequenceView` (file 04) unmodified for a single card. For
//  multi-card spreads this orchestrates several instances of it — 400ms between card
//  starts, a single combined haptic on the last card only — without reimplementing any
//  beat logic.
//

import SwiftUI

/// Silences a card's own reveal haptics so a multi-card spread fires only one combined
/// haptic (on the last card), not one per card.
private final class NoOpHapticEngine: HapticEngineProviding {
    func play(_ event: HapticEvent) {}
    func playShuffleRiffle() {}
}

struct RevealStepView: View {
    @ObservedObject var viewModel: ReadingFlowViewModel

    var body: some View {
        Group {
            if viewModel.orderedReadingCards.count > 1 {
                MultiCardRevealView(
                    cards: viewModel.orderedReadingCards,
                    contentFor: viewModel.revealContent(for:),
                    onFirstCardShuffleBegin: viewModel.handleFirstCardShuffleBegin,
                    onAllCardsRevealed: viewModel.handleAllCardsRevealed
                )
            } else if let card = viewModel.orderedReadingCards.first {
                RevealSequenceView(
                    content: viewModel.revealContent(for: card),
                    onShuffleBegin: viewModel.handleFirstCardShuffleBegin,
                    onSequenceComplete: viewModel.handleAllCardsRevealed
                )
            }
        }
        .background(Color.surfaceVoid.ignoresSafeArea())
    }
}

private struct MultiCardRevealView: View {
    let cards: [ReadingCard]
    let contentFor: (ReadingCard) -> RevealSequenceView.CardContent
    let onFirstCardShuffleBegin: () -> Void
    let onAllCardsRevealed: () -> Void

    @State private var activatedCount = 1
    @State private var completedCount = 0
    // §6.11/file 19: a fixed side-by-side HStack of 2-3 cards' worth of position-label text
    // and card art has no structural guard against overflowing screen width once Dynamic
    // Type reaches the accessibility range — switch to a scrollable, stacked layout there.
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                ScrollView {
                    VStack(spacing: Spacing.space24) {
                        cardRows
                    }
                    .padding(.vertical, Spacing.space24)
                }
            } else {
                HStack(spacing: Spacing.space16) {
                    cardRows
                }
            }
        }
        .padding(Spacing.ritualMargin)
        .task {
            for index in cards.indices where index > 0 {
                try? await Task.sleep(nanoseconds: 400_000_000)
                guard !Task.isCancelled else { return }
                activatedCount = index + 1
            }
        }
    }

    @ViewBuilder
    private var cardRows: some View {
        ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in
            VStack(spacing: Spacing.space8) {
                Text(card.positionLabel ?? "")
                    .overlineStyle()
                    .foregroundStyle(Color.textTertiary)

                if index < activatedCount {
                    RevealSequenceView(
                        content: contentFor(card),
                        onShuffleBegin: index == 0 ? onFirstCardShuffleBegin : {},
                        onSequenceComplete: { handleCardComplete() },
                        haptics: index == cards.count - 1 ? HapticEngine.shared : NoOpHapticEngine()
                    )
                } else {
                    Color.clear.frame(maxWidth: 220)
                }
            }
        }
    }

    private func handleCardComplete() {
        completedCount += 1
        if completedCount >= cards.count {
            onAllCardsRevealed()
        }
    }
}
