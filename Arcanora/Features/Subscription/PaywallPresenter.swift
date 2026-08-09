//
//  PaywallPresenter.swift
//  Arcanora
//
//  §14.2/step 7: the single place every trigger call site routes through, so the
//  frequency cap (≤2 more views within 7 days of a dismissal, once per session, only at
//  limit-reached/locked-feature moments) is enforced once, not re-implemented at each of
//  files 05/07/13's call sites. Injected as an `@EnvironmentObject` from `ArcanoraApp` so
//  onboarding, Home, and Journal can all reach the same instance (and therefore the same
//  in-memory session flag).
//

import Combine
import Foundation

extension PaywallTriggerMoment: Identifiable {
    var id: String {
        switch self {
        case .postOnboarding: return "postOnboarding"
        case .limitReached(let message): return "limitReached:\(message)"
        case .lockedFeature(let featureName, _): return "lockedFeature:\(featureName)"
        case .profileInitiated: return "profileInitiated"
        }
    }

    /// Only these two originate from the app noticing a limit/lock on its own — the
    /// frequency cap exists to stop the app from repeatedly interrupting the user, which
    /// has no meaning for a moment the user navigated to themselves (`.profileInitiated`)
    /// or the one-time end of onboarding (`.postOnboarding`).
    fileprivate var isSubjectToFrequencyCap: Bool {
        switch self {
        case .limitReached, .lockedFeature: return true
        case .postOnboarding, .profileInitiated: return false
        }
    }
}

@MainActor
final class PaywallPresenter: ObservableObject {
    @Published fileprivate(set) var activeTrigger: PaywallTriggerMoment?

    private let subscriptionRepository: SubscriptionRepository
    private let entitlementService: EntitlementSyncing
    private var hasShownCappedTriggerThisSession = false
    private var closedViaCompletion = false
    /// `activeTrigger` is already `nil` by the time `handleSheetDismissed()` runs
    /// (SwiftUI clears the binding before calling `onDismiss`) — this remembers what was
    /// showing just long enough to know whether that trigger was cap-subject.
    private var lastPresentedTrigger: PaywallTriggerMoment?

    init(subscriptionRepository: SubscriptionRepository, entitlementService: EntitlementSyncing) {
        self.subscriptionRepository = subscriptionRepository
        self.entitlementService = entitlementService
    }

    /// Returns `false` (and shows nothing) if a capped trigger is blocked by the
    /// frequency cap or the once-per-session rule — callers don't need to check first,
    /// this is the enforcement.
    @discardableResult
    func present(_ trigger: PaywallTriggerMoment) -> Bool {
        guard activeTrigger == nil else { return false } // never stack a second paywall
        if trigger.isSubjectToFrequencyCap {
            guard !hasShownCappedTriggerThisSession else { return false }
            guard (try? subscriptionRepository.isWithinPaywallFrequencyCap(now: Date())) ?? true else { return false }
            hasShownCappedTriggerThisSession = true
            try? subscriptionRepository.recordPaywallShown(now: Date())
        }
        activeTrigger = trigger
        lastPresentedTrigger = trigger
        return true
    }

    /// Called by `PaywallView`'s own close button — just closes it. The frequency-cap
    /// write happens once, from `handleSheetDismissed()` below, regardless of how the
    /// sheet actually closed (this button or a swipe), so it's never double-counted.
    func dismiss() {
        activeTrigger = nil
    }

    func handlePurchaseCompleted() {
        closedViaCompletion = true
        activeTrigger = nil
    }

    /// Wire to the presenting `.sheet`'s `onDismiss:` — SwiftUI calls this exactly once
    /// per close, from any cause (close button, swipe, or a completed purchase clearing
    /// the binding programmatically).
    func handleSheetDismissed() {
        defer { closedViaCompletion = false }
        guard !closedViaCompletion else { return }
        guard let trigger = lastPresentedTrigger, trigger.isSubjectToFrequencyCap else { return }
        try? subscriptionRepository.recordPaywallDismissed(now: Date())
    }

    func makeViewModel(for trigger: PaywallTriggerMoment) -> PaywallViewModel {
        PaywallViewModel(trigger: trigger, entitlementService: entitlementService)
    }
}
