//
//  PaywallPresenterTests.swift
//  Arcanora
//
//  Covers implementation file 16 step 7's frequency cap as enforced at the presentation
//  layer: capped moments respect the once-per-session + ≤2-more-within-7-days rules,
//  uncapped moments (post-onboarding, profile-initiated) always show, two paywalls never
//  stack, and a completed purchase is never counted as a "dismissal."
//

import CoreData
import XCTest
@testable import Arcanora

private final class StubEntitlementSyncing: EntitlementSyncing {
    func syncEntitlement() async {}
    func restorePurchases() async throws -> SubscriptionTier { .free }
    func purchase(_ plan: SubscriptionPlan) async throws -> SubscriptionTier { .free }
    func fetchAvailablePlans() async throws -> [SubscriptionPlan] { [] }
}

@MainActor
final class PaywallPresenterTests: XCTestCase {
    private var controller: PersistenceController!
    private var context: NSManagedObjectContext!
    private var subscriptionRepository: SubscriptionRepository!
    private var presenter: PaywallPresenter!

    override func setUpWithError() throws {
        controller = .inMemory
        context = controller.container.viewContext
        let userRepository = CoreDataUserRepository(context: context)
        subscriptionRepository = CoreDataSubscriptionRepository(context: context, userRepository: userRepository)
        presenter = PaywallPresenter(subscriptionRepository: subscriptionRepository, entitlementService: StubEntitlementSyncing())
    }

    func testUncappedMomentsAlwaysPresent() {
        XCTAssertTrue(presenter.present(.postOnboarding))
        presenter.dismiss()
        XCTAssertTrue(presenter.present(.profileInitiated))
    }

    func testCappedMomentRespectsOncePerSession() {
        XCTAssertTrue(presenter.present(.limitReached(message: "You've hit a limit.")))
        presenter.dismiss()
        XCTAssertFalse(presenter.present(.limitReached(message: "A different limit.")), "a second capped trigger in the same session must not show")
    }

    func testNeverStacksTwoPaywalls() {
        XCTAssertTrue(presenter.present(.postOnboarding))
        XCTAssertFalse(presenter.present(.limitReached(message: "x")), "must not present while one is already active")
    }

    func testDismissalIsRecordedExactlyOnceRegardlessOfPath() throws {
        _ = presenter.present(.limitReached(message: "x"))
        presenter.dismiss()
        presenter.handleSheetDismissed()

        let subscription = try subscriptionRepository.currentSubscription()
        XCTAssertNotNil(subscription.paywallLastDismissedAt)
        XCTAssertEqual(subscription.paywallViewsSinceDismissal, 0, "the dismissal itself is not an additional view")
    }

    func testCompletedPurchaseIsNeverRecordedAsADismissal() throws {
        _ = presenter.present(.limitReached(message: "x"))
        presenter.handlePurchaseCompleted()
        presenter.handleSheetDismissed()

        let subscription = try subscriptionRepository.currentSubscription()
        XCTAssertNil(subscription.paywallLastDismissedAt, "a successful purchase must never count against the frequency cap")
    }

    func testUncappedMomentDismissalDoesNotAffectTheCapEitherWay() throws {
        _ = presenter.present(.postOnboarding)
        presenter.dismiss()
        presenter.handleSheetDismissed()

        let subscription = try subscriptionRepository.currentSubscription()
        XCTAssertNil(subscription.paywallLastDismissedAt, "post-onboarding/profile-initiated moments are outside the frequency cap entirely")
    }
}
