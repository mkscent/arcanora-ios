//
//  DrawTypePickerSheet.swift
//  Arcanora
//
//  screens.png panel 02: "What kind of draw?" — a bottom sheet offering the four ways to start
//  a reading (card of the day, single card, three card, ask a question). All four map onto
//  `ReadingFlowEntryContext` cases that already exist; this sheet only decides which one to
//  hand back to its caller, it never touches `ReadingFlowViewModel` itself.
//

import SwiftUI

enum DrawType: Equatable {
    case dailyCard
    case singleCard
    case threeCard
    case askQuestion
}

struct DrawTypePickerSheet: View {
    @State var selection: DrawType
    /// Whether today's daily card has already been drawn — shows a "Drawn" badge on that row
    /// and, when it's the confirmed selection, resumes that reading instead of drawing again.
    let isDailyCardDrawn: Bool
    let onConfirm: (DrawType) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.space24) {
            VStack(alignment: .leading, spacing: Spacing.space4) {
                Text("What kind of draw?")
                    .font(.title1)
                    .fontWeight(.bold)
                    .foregroundStyle(Color.textPrimary)
                Text("Shuffle, cut, and read it back to you.")
                    .font(.bodyUI)
                    .foregroundStyle(Color.textSecondary)
            }

            VStack(spacing: Spacing.space12) {
                ForEach(rows, id: \.type) { row in
                    drawTypeRow(row)
                }
            }

            Spacer(minLength: 0)

            PrimaryButton(title: "Shuffle and draw") {
                dismiss()
                onConfirm(selection)
            }
        }
        .padding(Spacing.screenMargin)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .screenBackdrop()
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private struct Row {
        let type: DrawType
        let icon: String
        let title: String
        let subtitle: String
        let tint: Color
    }

    private var rows: [Row] {
        [
            Row(type: .dailyCard, icon: "sun.max.fill", title: "Card of the day", subtitle: "One card, drawn once, yours until midnight", tint: .accentGold),
            Row(type: .singleCard, icon: "rectangle.portrait", title: "Single card", subtitle: "A straight answer to whatever's on top", tint: .textTertiary),
            Row(type: .threeCard, icon: "rectangle.split.3x1", title: "Three card", subtitle: "Past, present, what's coming", tint: .accentSageText),
            Row(type: .askQuestion, icon: "questionmark.circle", title: "Ask a question", subtitle: "Write it first, then pull cards for it", tint: .accentGold),
        ]
    }

    private func drawTypeRow(_ row: Row) -> some View {
        let isSelected = selection == row.type
        return Button {
            selection = row.type
        } label: {
            HStack(spacing: Spacing.space16) {
                Image(systemName: row.icon)
                    .font(.title2)
                    .foregroundStyle(row.tint)
                    .frame(width: 32)

                VStack(alignment: .leading, spacing: Spacing.space4) {
                    Text(row.title)
                        .font(.bodyUI)
                        .fontWeight(.bold)
                        .foregroundStyle(Color.textPrimary)
                    Text(row.subtitle)
                        .font(.caption)
                        .foregroundStyle(Color.textSecondary)
                }

                Spacer(minLength: Spacing.space8)

                if row.type == .dailyCard, isDailyCardDrawn {
                    Text("Drawn")
                        .font(.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(Color.accentGoldText)
                        .padding(.horizontal, Spacing.space12)
                        .padding(.vertical, Spacing.space4)
                        .glassSurface(fallback: Color.surfaceOptionSelected, in: Capsule())
                }
            }
            .padding(Spacing.space16)
            .frame(minHeight: Geometry.minTouchTarget)
            .glassSurface(
                tint: isSelected ? Color.accentGold : nil,
                fallback: isSelected ? Color.surfaceOptionSelected : Color.surfaceCard,
                in: RoundedRectangle(cornerRadius: Geometry.optionRowRadius, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Geometry.optionRowRadius, style: .continuous)
                    .strokeBorder(isSelected ? Color.accentGold : Color.surfaceHairline, lineWidth: isSelected ? 1.5 : 0.5)
            )
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    Color.clear
        .sheet(isPresented: .constant(true)) {
            DrawTypePickerSheet(selection: .singleCard, isDailyCardDrawn: true) { _ in }
        }
}
