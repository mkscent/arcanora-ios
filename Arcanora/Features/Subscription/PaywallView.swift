//
//  PaywallView.swift
//  Arcanora
//
//  §14.3: a single scrolling sheet — no carousel, no video, no countdown, no fake
//  scarcity, no strikethrough-against-a-price-that-never-existed. Plan comparison and
//  Restore purchases are both reachable without scrolling (pinned in the bottom inset,
//  not inside the scroll content); the close affordance is unconditional in `body` — real
//  44×44pt, present from the very first rendered frame, never delayed or hidden.
//

import SwiftUI

struct PaywallView: View {
    @StateObject var viewModel: PaywallViewModel
    var onDismiss: (() -> Void)?
    var onCompleted: (() -> Void)?

    var body: some View {
        VStack(spacing: 0) {
            closeBar
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.space32) {
                    triggerHeadline
                    if viewModel.isLoadingPlans {
                        ProgressView().frame(maxWidth: .infinity).padding(.vertical, Spacing.space32)
                    } else {
                        plansSection
                    }
                    disclosuresSection
                }
                .padding(Spacing.screenMargin)
                .padding(.bottom, Spacing.space96)
            }
        }
        .background(Color.surfaceVoid.ignoresSafeArea())
        .safeAreaInset(edge: .bottom) { ctaFooter }
        .task { await viewModel.loadPlans() }
        .onChange(of: viewModel.didCompletePurchase) { _, completed in
            if completed { onCompleted?() }
        }
        .onChange(of: viewModel.didRestorePurchase) { _, restored in
            if restored { onCompleted?() }
        }
    }

    // MARK: - Close (unconditional, first frame — §14.3)

    private var closeBar: some View {
        HStack {
            Button {
                onDismiss?()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Color.textPrimary)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Close")
            Spacer()
        }
        .padding(.horizontal, Spacing.space8)
    }

    // MARK: - Per-trigger-moment framing (§14.2)

    @ViewBuilder
    private var triggerHeadline: some View {
        switch viewModel.trigger {
        case .postOnboarding:
            VStack(alignment: .leading, spacing: Spacing.space16) {
                Text("Readings that remember every one before them")
                    .font(.title1)
                    .foregroundStyle(Color.textPrimary)
                lockedInsightPreview
            }

        case .limitReached(let message):
            Text(message)
                .font(.title2)
                .foregroundStyle(Color.textPrimary)

        case .lockedFeature(let featureName, let valueDescription):
            VStack(alignment: .leading, spacing: Spacing.space8) {
                Text(featureName)
                    .font(.title2)
                    .foregroundStyle(Color.textPrimary)
                Text(valueDescription)
                    .font(.bodyRead)
                    .foregroundStyle(Color.textSecondary)
            }

        case .profileInitiated:
            // Deliberately plain — no headline flourish, no locked-insight preview. This
            // moment is user-initiated, comparative, and tonally distinct from the other
            // three per the brief's explicit instruction.
            Text("Arcanora Premium")
                .font(.title2)
                .foregroundStyle(Color.textPrimary)
        }
    }

    private var lockedInsightPreview: some View {
        HStack(spacing: Spacing.space12) {
            Image(systemName: "lock.fill")
                .foregroundStyle(Color.textTertiary)
            Text("You've drawn Cups in 34% of your readings — well above the usual 18%.")
                .font(.bodyRead)
                .foregroundStyle(Color.textSecondary)
                .redacted(reason: .placeholder)
        }
        .padding(Spacing.space16)
        .background(Color.surfaceCard)
        .clipShape(RoundedRectangle(cornerRadius: Geometry.cardRadius, style: .continuous))
    }

    // MARK: - Plan comparison (legible without scrolling — §14.3)

    private var plansSection: some View {
        VStack(spacing: Spacing.space12) {
            ForEach(viewModel.plans) { plan in
                planCard(plan)
            }
        }
    }

    private func planCard(_ plan: SubscriptionPlan) -> some View {
        let isSelected = viewModel.selectedPlanID == plan.id
        return Button {
            viewModel.selectedPlanID = plan.id
        } label: {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: Spacing.space4) {
                    Text(plan.localizedTitle)
                        .font(.bodyUI)
                        .foregroundStyle(Color.textPrimary)
                    if let intro = plan.introOfferDescription {
                        Text(intro)
                            .font(.caption)
                            .foregroundStyle(Color.textSecondary)
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: Spacing.space4) {
                    Text(plan.priceString)
                        .font(.bodyUI)
                        .foregroundStyle(Color.textPrimary)
                    if let monthly = plan.monthlyEquivalentPriceString {
                        Text("\(monthly)/mo")
                            .font(.caption)
                            .foregroundStyle(Color.textTertiary)
                    }
                }
            }
            .padding(Spacing.space16)
            .frame(minHeight: Geometry.minTouchTarget)
            .background(isSelected ? Color.accentGold.opacity(0.15) : Color.surfaceCard)
            .overlay(
                RoundedRectangle(cornerRadius: Geometry.cardRadius, style: .continuous)
                    .strokeBorder(isSelected ? Color.accentGold : Color.surfaceHairline, lineWidth: isSelected ? 2 : 0.5)
            )
            .clipShape(RoundedRectangle(cornerRadius: Geometry.cardRadius, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Apple-required disclosures

    private var disclosuresSection: some View {
        VStack(alignment: .leading, spacing: Spacing.space8) {
            Text("Subscriptions renew automatically unless cancelled at least 24 hours before the end of the current period. Manage or cancel any time in Settings \u{2192} Apple ID \u{2192} Subscriptions.")
                .font(.caption)
                .foregroundStyle(Color.textTertiary)
            HStack(spacing: Spacing.space16) {
                Link("Terms of Use", destination: Self.termsURL)
                Link("Privacy Policy", destination: Self.privacyURL)
            }
            .font(.caption)
        }
    }

    private static let termsURL = URL(string: "https://arcanora.invalid/terms")!
    private static let privacyURL = URL(string: "https://arcanora.invalid/privacy")!

    // MARK: - CTA + Restore (pinned, visible without scrolling — §14.3)

    private var ctaFooter: some View {
        VStack(spacing: Spacing.space8) {
            PrimaryButton(title: viewModel.isPurchasing ? "Processing…" : "Continue") {
                Task { await viewModel.purchaseSelectedPlan() }
            }
            .disabled(viewModel.selectedPlanID == nil || viewModel.isPurchasing || viewModel.isLoadingPlans)

            Button {
                Task { await viewModel.restore() }
            } label: {
                Text("Restore purchases")
                    .font(.caption)
                    .foregroundStyle(Color.textSecondary)
                    .frame(minHeight: Geometry.minTouchTarget)
            }
            .disabled(viewModel.isPurchasing)

            if let errorMessage = viewModel.errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(Color.accentBurgundy)
            }
        }
        .padding(.horizontal, Spacing.screenMargin)
        .padding(.top, Spacing.space12)
        .padding(.bottom, Spacing.space8)
        .background(Color.surfaceRaised)
    }
}
