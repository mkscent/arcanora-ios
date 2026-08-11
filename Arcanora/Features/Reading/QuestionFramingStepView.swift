//
//  QuestionFramingStepView.swift
//  Arcanora
//
//  §7.4 step 1. The question field is optional and explicitly labelled so — requiring a
//  question is a conversion killer for the Daily Reader persona. The spread selector only
//  renders when entered from the Read tab; Daily Card and Home's quick actions already
//  have a preset spread.
//

import SwiftUI

struct QuestionFramingStepView: View {
    @ObservedObject var viewModel: ReadingFlowViewModel

    private var pickableSpreads: [Spread] {
        viewModel.availableSpreads.filter { $0.slug != "daily-card" }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.space32) {
                VStack(alignment: .leading, spacing: Spacing.space8) {
                    Text("What's on your mind?")
                        .font(.title1)
                        .foregroundStyle(Color.textPrimary)
                    Text("Optional")
                        .overlineStyle()
                        .foregroundStyle(Color.textTertiary)
                }

                QuestionFieldShell(text: $viewModel.question, placeholder: "What do you need clarity on?")

                VStack(alignment: .leading, spacing: Spacing.space12) {
                    Text("Category")
                        .font(.title2)
                        .foregroundStyle(Color.textPrimary)
                    categoryChips
                }

                if viewModel.showsSpreadSelector {
                    VStack(alignment: .leading, spacing: Spacing.space12) {
                        Text("Spread")
                            .font(.title2)
                            .foregroundStyle(Color.textPrimary)
                        spreadPicker
                    }
                }
            }
            .padding(Spacing.screenMargin)
            // Room for the pinned bottom actions.
            .padding(.bottom, Spacing.space96)
        }
        .background(Color.surfaceVoid)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: Spacing.space12) {
                PrimaryButton(title: "Continue", showsArrow: true, action: viewModel.confirmQuestionAndProceedToDraw)
                    .disabled(viewModel.selectedSpread == nil)
                TextButton(title: "Draw without a question") {
                    viewModel.question = ""
                    viewModel.confirmQuestionAndProceedToDraw()
                }
            }
            .padding(Spacing.screenMargin)
            .background(Color.surfaceVoid)
        }
    }

    private var categoryChips: some View {
        glassGroup {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: Spacing.space8)], spacing: Spacing.space8) {
                ForEach(viewModel.availableCategories, id: \.self) { category in
                    let isSelected = viewModel.selectedCategory == category
                    Button {
                        viewModel.selectedCategory = isSelected ? nil : category
                    } label: {
                        Text(category)
                            .font(.bodyUI)
                            .foregroundStyle(isSelected ? Color.inkOnGold : Color.textPrimary)
                            .padding(.horizontal, Spacing.space16)
                            .frame(minHeight: Geometry.minTouchTarget)
                            .frame(maxWidth: .infinity)
                            .selectableChipBackground(isSelected: isSelected)
                    }
                }
            }
        }
    }

    private var spreadPicker: some View {
        glassGroup {
            VStack(spacing: Spacing.space8) {
                ForEach(pickableSpreads, id: \.id) { spread in
                    let isSelected = viewModel.selectedSpread?.id == spread.id
                    Button {
                        viewModel.selectedSpread = spread
                    } label: {
                        HStack {
                            Text(spread.name ?? "")
                                .font(.bodyUI)
                                .foregroundStyle(Color.textPrimary)
                            Spacer()
                            if isSelected {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(Color.accentGold)
                            }
                        }
                        .padding(Spacing.space16)
                        .frame(minHeight: Geometry.minTouchTarget)
                        .glassSurface(fallback: Color.surfaceCard, in: RoundedRectangle(cornerRadius: Geometry.inputRadius, style: .continuous))
                    }
                }
            }
        }
    }
}
