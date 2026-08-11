//
//  OnboardingOptionRow.swift
//  Arcanora
//
//  Shared row for onboarding's single- and multi-select steps, styled to the ui.png
//  reference: a soft, large-radius card with an optional subtitle line and a trailing
//  radio (single-select) or checkbox (multi-select) indicator — selected rows get a
//  pale tinted fill, an accent-colored border, and an accent-colored title.
//

import SwiftUI

struct OnboardingOptionRow: View {
    enum Indicator {
        case radio
        case checkbox
    }

    let title: String
    var subtitle: String?
    let isSelected: Bool
    var indicator: Indicator = .radio
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: Spacing.space12) {
                VStack(alignment: .leading, spacing: Spacing.space4) {
                    Text(title)
                        .font(.bodyRead)
                        .fontWeight(.bold)
                        .foregroundStyle(isSelected ? Color.accentGoldText : Color.textPrimary)
                    if let subtitle {
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(Color.textSecondary)
                    }
                }
                Spacer(minLength: Spacing.space12)
                indicatorGlyph
            }
            .padding(Spacing.space16)
            .frame(minHeight: Geometry.minTouchTarget)
            .glassSurface(
                // A pale tinted card, not a solid fill (ui.png reference) — full-strength
                // `.accentGold` reads as a solid button, which the row's own border and
                // filled indicator already convey "selected" without needing.
                tint: isSelected ? Color.accentGold.opacity(0.16) : nil,
                fallback: isSelected ? Color.surfaceOptionSelected : Color.surfaceOption,
                in: RoundedRectangle(cornerRadius: Geometry.optionRowRadius, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Geometry.optionRowRadius, style: .continuous)
                    .strokeBorder(isSelected ? Color.accentGold : Color.clear, lineWidth: 1.5)
            )
        }
        .buttonStyle(.plain)
        // §6.11: selection is conveyed by fill/border for sighted users — this is the
        // non-visual equivalent, since VoiceOver never announces color or border changes.
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private var indicatorGlyph: some View {
        ZStack {
            switch indicator {
            case .radio:
                Circle()
                    .strokeBorder(Color.textTertiary.opacity(0.35), lineWidth: 1.5)
                    .opacity(isSelected ? 0 : 1)
                if isSelected {
                    Circle().fill(Color.accentGold)
                }
            case .checkbox:
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(Color.textTertiary.opacity(0.35), lineWidth: 1.5)
                    .opacity(isSelected ? 0 : 1)
                if isSelected {
                    RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.accentGold)
                }
            }
            if isSelected {
                Image(systemName: "checkmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Color.inkOnGold)
            }
        }
        .frame(width: Geometry.optionIndicatorSize, height: Geometry.optionIndicatorSize)
    }
}

#Preview {
    VStack(spacing: Spacing.space8) {
        OnboardingOptionRow(title: "New to tarot", subtitle: "Never pulled a card. Start me at the beginning.", isSelected: false) {}
        OnboardingOptionRow(title: "Occasional", subtitle: "I pull now and then and mostly follow along.", isSelected: true) {}
    }
    .padding(Spacing.screenMargin)
    .background(Color.surfaceVoid)
}
