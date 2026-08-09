//
//  OnboardingFlowView.swift
//  Arcanora
//
//  §7.2: six linear steps. Back is always available from steps 2–6; the four-dot progress
//  indicator renders only on steps 2–4 (interests/experience/reading style) so the
//  "bounded sequence" feeling applies specifically to the preference-gathering steps, not
//  to the intro, the real reading, or notifications.
//

import SwiftUI

struct OnboardingFlowView: View {
    @StateObject private var viewModel: OnboardingViewModel
    @State private var isReduceMotionEnabled = UIAccessibility.isReduceMotionEnabled

    init(viewModel: OnboardingViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            stepContent
        }
        .background(Color.surfaceVoid.ignoresSafeArea())
        // §6.11: an instant step swap under Reduce Motion, rather than the cross-fade —
        // same pattern file 04's reveal sequence already uses.
        .animation(isReduceMotionEnabled ? nil : Motion.standard, value: viewModel.step)
        .onAppear { isReduceMotionEnabled = UIAccessibility.isReduceMotionEnabled }
        .onReceive(NotificationCenter.default.publisher(for: UIAccessibility.reduceMotionStatusDidChangeNotification)) { _ in
            isReduceMotionEnabled = UIAccessibility.isReduceMotionEnabled
        }
    }

    @ViewBuilder
    private var header: some View {
        if viewModel.canGoBack || viewModel.showsProgressDots {
            ZStack {
                if viewModel.showsProgressDots {
                    progressDots
                }
                if viewModel.canGoBack {
                    HStack {
                        Button(action: viewModel.goBack) {
                            Image(systemName: "chevron.left")
                                .foregroundStyle(Color.textPrimary)
                                .frame(minWidth: Geometry.minTouchTarget, minHeight: Geometry.minTouchTarget)
                        }
                        .accessibilityLabel("Back")
                        Spacer()
                    }
                    .padding(.horizontal, Spacing.space8)
                }
            }
            .padding(.top, Spacing.space8)
        }
    }

    /// Four dots total — one per pre-reading step (introduction, interests, experience,
    /// reading style) — even though the indicator itself is only ever visible during
    /// steps 2–4 (§7.2).
    private var progressDots: some View {
        HStack(spacing: Spacing.space8) {
            ForEach(0..<4, id: \.self) { index in
                Circle()
                    .fill(index <= viewModel.step.rawValue ? Color.accentGold : Color.surfaceHairline)
                    .frame(width: 6, height: 6)
            }
        }
    }

    @ViewBuilder
    private var stepContent: some View {
        switch viewModel.step {
        case .introduction:
            IntroductionStepView(onContinue: viewModel.advanceFromIntroduction)
        case .interests:
            MultiSelectStepView(
                title: "What draws you to tarot?",
                options: viewModel.interestOptions,
                selection: $viewModel.selectedInterests,
                canContinue: viewModel.canProceedFromInterests,
                onContinue: viewModel.advanceFromInterests
            )
        case .experience:
            SingleSelectStepView(
                title: "Your experience with tarot?",
                options: viewModel.experienceOptions,
                selection: $viewModel.selectedExperience,
                onContinue: viewModel.advanceFromExperience
            )
        case .readingStyle:
            SingleSelectStepView(
                title: "How do you like your readings?",
                options: viewModel.readingStyleOptions,
                selection: $viewModel.selectedReadingStyle,
                onContinue: viewModel.advanceFromReadingStyle
            )
        case .firstReading:
            if let firstReading = FirstReadingStepView(onReachedInterpretation: viewModel.advanceFromFirstReading) {
                firstReading
            } else {
                VStack(spacing: Spacing.space16) {
                    Text("Getting things ready…")
                        .font(.bodyRead)
                        .foregroundStyle(Color.textSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        case .notifications:
            NotificationsStepView(
                dailyCardTime: $viewModel.dailyCardTime,
                isRequesting: viewModel.isRequestingNotificationPermission,
                onAccept: viewModel.acceptNotifications,
                onDecline: viewModel.declineNotifications
            )
        }
    }
}

// MARK: - Step 1 — Introduction

private struct IntroductionStepView: View {
    let onContinue: () -> Void

    var body: some View {
        VStack(spacing: Spacing.space32) {
            Spacer()
            CardBackView()
                .frame(maxWidth: 200)
            Text("Tarot that remembers your journey.")
                .font(.title1)
                .foregroundStyle(Color.textPrimary)
                .multilineTextAlignment(.center)
            Spacer()
            PrimaryButton(title: "Begin", action: onContinue)
        }
        .padding(Spacing.ritualMargin)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Steps 2–4 shared chip pickers

private struct MultiSelectStepView: View {
    let title: String
    let options: [String]
    @Binding var selection: Set<String>
    let canContinue: Bool
    let onContinue: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.space32) {
            Text(title)
                .font(.title1)
                .foregroundStyle(Color.textPrimary)

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: Spacing.space8)], spacing: Spacing.space8) {
                ForEach(options, id: \.self) { option in
                    let isSelected = selection.contains(option)
                    Button {
                        if isSelected {
                            selection.remove(option)
                        } else {
                            selection.insert(option)
                        }
                    } label: {
                        Text(option)
                            .font(.bodyUI)
                            .foregroundStyle(isSelected ? Color.surfaceVoid : Color.textPrimary)
                            .padding(.horizontal, Spacing.space16)
                            .frame(minHeight: Geometry.minTouchTarget)
                            .frame(maxWidth: .infinity)
                            .background(isSelected ? Color.accentGold : Color.surfaceCard)
                            .clipShape(RoundedRectangle(cornerRadius: Geometry.chipRadius, style: .continuous))
                    }
                }
            }

            Spacer()
            PrimaryButton(title: "Continue", action: onContinue)
                .disabled(!canContinue)
        }
        .padding(Spacing.screenMargin)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct SingleSelectStepView: View {
    let title: String
    let options: [String]
    @Binding var selection: String?
    let onContinue: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.space32) {
            Text(title)
                .font(.title1)
                .foregroundStyle(Color.textPrimary)

            VStack(spacing: Spacing.space8) {
                ForEach(options, id: \.self) { option in
                    let isSelected = selection == option
                    Button {
                        selection = option
                    } label: {
                        HStack {
                            Text(option)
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
                        .background(Color.surfaceCard)
                        .overlay(
                            RoundedRectangle(cornerRadius: Geometry.inputRadius, style: .continuous)
                                .strokeBorder(isSelected ? Color.accentGold : Color.clear, lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: Geometry.inputRadius, style: .continuous))
                    }
                }
            }

            Spacer()
            PrimaryButton(title: "Continue", action: onContinue)
                .disabled(selection == nil)
        }
        .padding(Spacing.screenMargin)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
