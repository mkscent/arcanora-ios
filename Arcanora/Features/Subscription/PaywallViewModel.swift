//
//  PaywallViewModel.swift
//  Arcanora
//
//  §14.2: four distinct trigger moments, each with its own framing — kept as one enum
//  with associated data (not a single generic "show paywall" call) so the view can render
//  each moment's specified copy without losing why it's showing.
//

import Combine
import Foundation

enum PaywallTriggerMoment: Equatable {
    /// File 07, after first reading + interpretation + journal prompt — the primary
    /// moment, preceded by a locked-insight preview so the value is concrete.
    case postOnboarding
    /// File 05/09/10/13 — names the specific limit hit, never generic copy.
    case limitReached(message: String)
    /// Any premium-gated entry point — opens with that feature's own value, not a
    /// generic feature grid.
    case lockedFeature(featureName: String, valueDescription: String)
    /// Profile → Subscription, user-initiated — plain and comparative, no persuasion
    /// copy; visually/tonally distinct from the other three.
    case profileInitiated
}

@MainActor
final class PaywallViewModel: ObservableObject {
    @Published private(set) var plans: [SubscriptionPlan] = []
    @Published var selectedPlanID: String?
    @Published private(set) var isLoadingPlans = false
    @Published private(set) var isPurchasing = false
    @Published var errorMessage: String?
    @Published private(set) var didCompletePurchase = false
    @Published private(set) var didRestorePurchase = false

    let trigger: PaywallTriggerMoment
    private let entitlementService: EntitlementSyncing
    private let isLifetimeTierOffered: Bool

    var selectedPlan: SubscriptionPlan? {
        plans.first { $0.id == selectedPlanID }
    }

    init(
        trigger: PaywallTriggerMoment,
        entitlementService: EntitlementSyncing,
        remoteConfig: SubscriptionRemoteConfigProviding = DefaultSubscriptionRemoteConfig()
    ) {
        self.trigger = trigger
        self.entitlementService = entitlementService
        self.isLifetimeTierOffered = remoteConfig.isLifetimeTierOffered
    }

    func loadPlans() async {
        isLoadingPlans = true
        defer { isLoadingPlans = false }
        do {
            var fetched = try await entitlementService.fetchAvailablePlans()
            // [DECISION D-7]: never offer a lifetime tier outside a deliberately
            // configured launch window — filtered here regardless of what the store
            // happens to return, so the remote-config flag is the actual gate, not
            // whatever product IDs are live in App Store Connect at any given moment.
            if !isLifetimeTierOffered {
                fetched.removeAll { $0.kind == .lifetime }
            }
            plans = fetched
            // §14.3 step 3: Annual is the default selection.
            selectedPlanID = fetched.first { $0.kind == .annual }?.id ?? fetched.first?.id
        } catch {
            errorMessage = "Couldn't load plans. Check your connection and try again."
        }
    }

    func purchaseSelectedPlan() async {
        guard let plan = selectedPlan else { return }
        isPurchasing = true
        defer { isPurchasing = false }
        do {
            let tier = try await entitlementService.purchase(plan)
            didCompletePurchase = (tier == .premium)
        } catch {
            errorMessage = "That didn't go through. Try again?"
        }
    }

    func restore() async {
        isPurchasing = true
        defer { isPurchasing = false }
        do {
            let tier = try await entitlementService.restorePurchases()
            if tier == .premium {
                didRestorePurchase = true
            } else {
                errorMessage = "No previous purchases found for this Apple ID."
            }
        } catch {
            errorMessage = "Restore failed. Try again?"
        }
    }
}
