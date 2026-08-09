//
//  DrawStepView.swift
//  Arcanora
//
//  §7.4 step 2. Full-bleed, ritual margins, near-empty — a single card back and one
//  instruction line. Multi-card spreads require one tap per position; the underlying draw
//  still happens exactly once, on the first tap (`ReadingFlowViewModel.handleDeckTap`),
//  never before it.
//

import SwiftUI

struct DrawStepView: View {
    @ObservedObject var viewModel: ReadingFlowViewModel

    private var isDailyCard: Bool {
        if case .dailyCard = viewModel.entryContext { return true }
        return false
    }

    private var currentPositionLabel: String? {
        guard !isDailyCard, let spread = viewModel.selectedSpread, spread.cardCount > 1 else { return nil }
        let positions = ((spread.positions as? Set<SpreadPosition>) ?? []).sorted { $0.index < $1.index }
        let index = min(Int(viewModel.tappedPositionCount), max(positions.count - 1, 0))
        guard positions.indices.contains(index) else { return nil }
        return positions[index].label
    }

    private var instructionLine: String {
        isDailyCard ? "Tap to draw today's card." : "Tap the deck to draw."
    }

    var body: some View {
        VStack(spacing: Spacing.space32) {
            Spacer()

            if isDailyCard {
                Text("Today")
                    .overlineStyle()
                    .foregroundStyle(Color.textTertiary)
            } else if let label = currentPositionLabel {
                Text(label)
                    .overlineStyle()
                    .foregroundStyle(Color.textTertiary)
            }

            Button(action: viewModel.handleDeckTap) {
                CardBackView()
                    .frame(maxWidth: 220)
            }
            .buttonStyle(.plain)

            Text(instructionLine)
                .font(.bodyRead)
                .foregroundStyle(Color.textSecondary)
                .multilineTextAlignment(.center)

            // §6.10 Error state: inline, in place, naming what happened then what to do —
            // never a system alert for a recoverable failure.
            if let drawErrorMessage = viewModel.drawErrorMessage {
                Text(drawErrorMessage)
                    .font(.caption)
                    .foregroundStyle(Color.accentBurgundy)
                    .multilineTextAlignment(.center)
            }

            Spacer()
        }
        .padding(Spacing.ritualMargin)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.surfaceVoid)
    }
}
