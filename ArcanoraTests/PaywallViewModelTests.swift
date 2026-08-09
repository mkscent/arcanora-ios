//
//  PaywallViewModelTests.swift
//  Arcanora
//
//  Covers implementation file 16 steps 3/8: Annual is the default plan selection, a
//  lifetime plan is filtered out unless remote config explicitly offers it ([DECISION
//  D-7] — never ship one unconditionally), and purchase/restore success and failure paths
//  update state correctly.
//

import XCTest
@testable import Arcanora

private struct FakeRemoteConfig: SubscriptionRemoteConfigProviding {
    var isTrialPaymentGated: Bool = true
    var isLifetimeTierOffered: Bool
}

private final class FakeEntitlementSyncing: EntitlementSyncing {
    enum Behavior {
        case succeed
        case fail
    }

    var plans: [SubscriptionPlan] = []
    var purchaseBehavior: Behavior = .succeed
    var restoreBehavior: Behavior = .succeed
    var restoreResultTier: SubscriptionTier = .premium

    func syncEntitlement() async {}

    func restorePurchases() async throws -> SubscriptionTier {
        switch restoreBehavior {
        case .succeed: return restoreResultTier
        case .fail: throw EntitlementSyncError.planNotFound
        }
    }

    func purchase(_ plan: SubscriptionPlan) async throws -> SubscriptionTier {
        switch purchaseBehavior {
        case .succeed: return .premium
        case .fail: throw EntitlementSyncError.planNotFound
        }
    }

    func fetchAvailablePlans() async throws -> [SubscriptionPlan] { plans }
}

@MainActor
final class PaywallViewModelTests: XCTestCase {
    private static func plan(id: String, kind: SubscriptionPlan.Kind) -> SubscriptionPlan {
        SubscriptionPlan(id: id, kind: kind, localizedTitle: id, priceString: "$0.00", monthlyEquivalentPriceString: nil, introOfferDescription: nil)
    }

    func testAnnualIsSelectedByDefault() async {
        let service = FakeEntitlementSyncing()
        service.plans = [Self.plan(id: "monthly", kind: .monthly), Self.plan(id: "annual", kind: .annual)]
        let viewModel = PaywallViewModel(trigger: .profileInitiated, entitlementService: service, remoteConfig: FakeRemoteConfig(isLifetimeTierOffered: false))

        await viewModel.loadPlans()

        XCTAssertEqual(viewModel.selectedPlanID, "annual")
    }

    func testLifetimePlanIsFilteredOutUnlessRemoteConfigOffersIt() async {
        let service = FakeEntitlementSyncing()
        service.plans = [Self.plan(id: "annual", kind: .annual), Self.plan(id: "lifetime", kind: .lifetime)]

        let hiddenViewModel = PaywallViewModel(trigger: .profileInitiated, entitlementService: service, remoteConfig: FakeRemoteConfig(isLifetimeTierOffered: false))
        await hiddenViewModel.loadPlans()
        XCTAssertFalse(hiddenViewModel.plans.contains { $0.kind == .lifetime }, "[DECISION D-7]: never shown unless explicitly configured")

        let shownViewModel = PaywallViewModel(trigger: .profileInitiated, entitlementService: service, remoteConfig: FakeRemoteConfig(isLifetimeTierOffered: true))
        await shownViewModel.loadPlans()
        XCTAssertTrue(shownViewModel.plans.contains { $0.kind == .lifetime })
    }

    func testSuccessfulPurchaseSetsDidCompletePurchase() async {
        let service = FakeEntitlementSyncing()
        service.plans = [Self.plan(id: "annual", kind: .annual)]
        service.purchaseBehavior = .succeed
        let viewModel = PaywallViewModel(trigger: .profileInitiated, entitlementService: service, remoteConfig: FakeRemoteConfig(isLifetimeTierOffered: false))
        await viewModel.loadPlans()

        await viewModel.purchaseSelectedPlan()

        XCTAssertTrue(viewModel.didCompletePurchase)
        XCTAssertNil(viewModel.errorMessage)
    }

    func testFailedPurchaseSurfacesAnErrorWithoutCompletingPurchase() async {
        let service = FakeEntitlementSyncing()
        service.plans = [Self.plan(id: "annual", kind: .annual)]
        service.purchaseBehavior = .fail
        let viewModel = PaywallViewModel(trigger: .profileInitiated, entitlementService: service, remoteConfig: FakeRemoteConfig(isLifetimeTierOffered: false))
        await viewModel.loadPlans()

        await viewModel.purchaseSelectedPlan()

        XCTAssertFalse(viewModel.didCompletePurchase)
        XCTAssertNotNil(viewModel.errorMessage)
    }

    func testRestoreWithNoPriorPurchaseSurfacesAMessageRatherThanFalseSuccess() async {
        let service = FakeEntitlementSyncing()
        service.restoreBehavior = .succeed
        service.restoreResultTier = .free
        let viewModel = PaywallViewModel(trigger: .profileInitiated, entitlementService: service, remoteConfig: FakeRemoteConfig(isLifetimeTierOffered: false))

        await viewModel.restore()

        XCTAssertFalse(viewModel.didRestorePurchase)
        XCTAssertNotNil(viewModel.errorMessage)
    }

    func testRestoreWithAPriorPurchaseSucceeds() async {
        let service = FakeEntitlementSyncing()
        service.restoreBehavior = .succeed
        service.restoreResultTier = .premium
        let viewModel = PaywallViewModel(trigger: .profileInitiated, entitlementService: service, remoteConfig: FakeRemoteConfig(isLifetimeTierOffered: false))

        await viewModel.restore()

        XCTAssertTrue(viewModel.didRestorePurchase)
    }
}
