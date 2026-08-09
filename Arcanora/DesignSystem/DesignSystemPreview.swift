//
//  DesignSystemPreview.swift
//  Arcanora
//
//  Renders every token and shared component in one canvas so future files/reviewers can
//  visually sanity-check the design system without hunting through the app.
//

import SwiftUI

private struct TokenSwatch: View {
    let name: String
    let color: Color

    var body: some View {
        VStack(spacing: Spacing.space4) {
            RoundedRectangle(cornerRadius: Geometry.chipRadius, style: .continuous)
                .fill(color)
                .frame(height: 44)
                .overlay(
                    RoundedRectangle(cornerRadius: Geometry.chipRadius, style: .continuous)
                        .strokeBorder(Color.textPrimary.opacity(0.12), lineWidth: 0.5)
                )
            Text(name)
                .font(.caption)
                .foregroundStyle(Color.textTertiary)
        }
    }
}

struct DesignSystemPreview: View {
    @State private var question = ""
    @State private var mood: String? = "Hopeful"
    @State private var isSheetPresented = false

    private let swatchColumns = Array(repeating: GridItem(.flexible(), spacing: Spacing.space8), count: 4)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.space32) {
                section("Colour") {
                    LazyVGrid(columns: swatchColumns, spacing: Spacing.space8) {
                        TokenSwatch(name: "void", color: .surfaceVoid)
                        TokenSwatch(name: "raised", color: .surfaceRaised)
                        TokenSwatch(name: "card", color: .surfaceCard)
                        TokenSwatch(name: "hairline", color: .surfaceHairline)
                        TokenSwatch(name: "gold", color: .accentGold)
                        TokenSwatch(name: "gold-dim", color: .accentGoldDim)
                        TokenSwatch(name: "burgundy", color: .accentBurgundy)
                        TokenSwatch(name: "verdigris", color: .accentVerdigris)
                    }
                }

                section("Type scale") {
                    VStack(alignment: .leading, spacing: Spacing.space12) {
                        Text("Ritual").font(.ritual).foregroundStyle(Color.textPrimary)
                        Text("Title 1").font(.title1).foregroundStyle(Color.textPrimary)
                        Text("Title 2").font(.title2).foregroundStyle(Color.textPrimary)
                        Text("Body Read — the quiet hour before dawn").font(.bodyRead).foregroundStyle(Color.textPrimary)
                        Text("Body UI — forms, settings, lists").font(.bodyUI).foregroundStyle(Color.textPrimary)
                        Text("Caption — 2 minutes ago").font(.caption).foregroundStyle(Color.textSecondary)
                        Text("Overline label").overlineStyle().foregroundStyle(Color.textTertiary)
                    }
                }

                section("Cards") {
                    HStack(spacing: Spacing.space16) {
                        CardBackView()
                        CardFaceView(artwork: Image(systemName: "moon.stars.fill"))
                        CardFaceView(artwork: Image(systemName: "sun.max.fill"), isReversed: true)
                    }
                }

                section("Buttons") {
                    VStack(spacing: Spacing.space12) {
                        PrimaryButton(title: "Draw a card") {}
                        SecondaryButton(title: "Not now") {}
                        TextButton(title: "See all") {}
                    }
                }

                section("Question field") {
                    QuestionFieldShell(text: $question, placeholder: "What do you need clarity on?")
                }

                section("Interpretation block") {
                    InterpretationBlockShell(label: "Upright") {
                        Text("A moment of clarity arrives quietly, not as a thunderclap but as a settling.")
                    }
                }

                section("Insight card") {
                    InsightCardShell(
                        statistic: "3 of your last 5 readings",
                        meaning: "drew a Cups card — a season leaning toward feeling over doing.",
                        ctaTitle: "View pattern",
                        ctaAction: {}
                    )
                }

                section("Mood selector") {
                    MoodSelectorShell(
                        options: ["Calm", "Anxious", "Hopeful", "Tired", "Grateful", "Uncertain", "Joyful", "Restless"],
                        selection: $mood
                    )
                }

                section("Sheet") {
                    SecondaryButton(title: "Present sheet") { isSheetPresented = true }
                }

                section("Empty state") {
                    EmptyStateView(message: "Your readings will gather here.", actionTitle: "Draw your first card") {}
                }
            }
            .padding(Spacing.screenMargin)
        }
        .background(Color.surfaceVoid)
        .appSheet(isPresented: $isSheetPresented) {
            Text("Detented sheet content")
                .font(.bodyUI)
                .foregroundStyle(Color.textPrimary)
        }
    }

    @ViewBuilder
    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Spacing.space12) {
            Text(title)
                .overlineStyle()
                .foregroundStyle(Color.textTertiary)
            content()
        }
    }
}

#Preview {
    DesignSystemPreview()
}
