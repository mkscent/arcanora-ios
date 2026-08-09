//
//  SubscriptionRepositoryTests.swift
//  ArcanoraTests
//
//  Covers implementation file 16 step 4 (7-day offline entitlement degrade, never
//  touching Reading/JournalEntry) and step 7 (the paywall frequency cap's arithmetic:
//  ≤2 more views within 7 days of a dismissal).
//

import CoreData
import XCTest
@testable import Arcanora

final class SubscriptionRepositoryTests: XCTestCase {
    private var controller: PersistenceController!
    private var context: NSManagedObjectContext!
    private var subscriptionRepository: SubscriptionRepository!

    override func setUpWithError() throws {
        controller = .inMemory
        context = controller.container.viewContext
        let userRepository = CoreDataUserRepository(context: context)
        subscriptionRepository = CoreDataSubscriptionRepository(context: context, userRepository: userRepository)
    }

    // MARK: - Entitlement caching

    func testUpdateFromValidatedEntitlementPersistsEveryField() throws {
        let now = Date()
        let expiresAt = now.addingTimeInterval(30 * 24 * 60 * 60)

        try subscriptionRepository.updateFromValidatedEntitlement(tier: .premium, source: "revenuecat", expiresAt: expiresAt, validatedAt: now)

        let subscription = try subscriptionRepository.currentSubscription()
        XCTAssertEqual(subscription.tier, "premium")
        XCTAssertEqual(subscription.source, "revenuecat")
        XCTAssertEqual(subscription.expiresAt, expiresAt)
        XCTAssertEqual(subscription.lastValidatedAt, now)
    }

    // MARK: - Offline degrade (step 4)

    func testPremiumDegradesToFreeOnlyPastTheGracePeriod() throws {
        let now = Date()
        let gracePeriod: TimeInterval = 7 * 24 * 60 * 60

        try subscriptionRepository.updateFromValidatedEntitlement(tier: .premium, source: "revenuecat", expiresAt: nil, validatedAt: now.addingTimeInterval(-6 * 24 * 60 * 60))
        XCTAssertEqual(try subscriptionRepository.degradeToFreeIfStale(now: now, offlineGracePeriod: gracePeriod), .premium, "still within the 7-day grace period")

        try subscriptionRepository.updateFromValidatedEntitlement(tier: .premium, source: "revenuecat", expiresAt: nil, validatedAt: now.addingTimeInterval(-8 * 24 * 60 * 60))
        XCTAssertEqual(try subscriptionRepository.degradeToFreeIfStale(now: now, offlineGracePeriod: gracePeriod), .free, "past the grace period — must degrade")

        let subscription = try subscriptionRepository.currentSubscription()
        XCTAssertEqual(subscription.tier, "free")
    }

    func testFreeTierIsUnaffectedByTheStalenessCheck() throws {
        let now = Date()
        try subscriptionRepository.updateFromValidatedEntitlement(tier: .free, source: "revenuecat", expiresAt: nil, validatedAt: now.addingTimeInterval(-365 * 24 * 60 * 60))
        XCTAssertEqual(try subscriptionRepository.degradeToFreeIfStale(now: now, offlineGracePeriod: 7 * 24 * 60 * 60), .free)
    }

    // MARK: - Paywall frequency cap (step 7)

    func testFrequencyCapAllowsUpToTwoAdditionalViewsWithinSevenDays() throws {
        let now = Date()
        XCTAssertTrue(try subscriptionRepository.isWithinPaywallFrequencyCap(now: now), "no dismissal recorded yet — nothing to cap")

        try subscriptionRepository.recordPaywallDismissed(now: now)
        XCTAssertTrue(try subscriptionRepository.isWithinPaywallFrequencyCap(now: now))

        try subscriptionRepository.recordPaywallShown(now: now.addingTimeInterval(60))
        XCTAssertTrue(try subscriptionRepository.isWithinPaywallFrequencyCap(now: now.addingTimeInterval(60)), "1 of 2 additional views used")

        try subscriptionRepository.recordPaywallShown(now: now.addingTimeInterval(120))
        XCTAssertFalse(try subscriptionRepository.isWithinPaywallFrequencyCap(now: now.addingTimeInterval(120)), "2 of 2 additional views used — cap reached")
    }

    func testFrequencyCapResetsAfterSevenDays() throws {
        let now = Date()
        try subscriptionRepository.recordPaywallDismissed(now: now)
        try subscriptionRepository.recordPaywallShown(now: now.addingTimeInterval(60))
        try subscriptionRepository.recordPaywallShown(now: now.addingTimeInterval(120))
        XCTAssertFalse(try subscriptionRepository.isWithinPaywallFrequencyCap(now: now.addingTimeInterval(120)))

        let eightDaysLater = now.addingTimeInterval(8 * 24 * 60 * 60)
        XCTAssertTrue(try subscriptionRepository.isWithinPaywallFrequencyCap(now: eightDaysLater), "outside the 7-day window — the cap no longer applies")
    }

    func testANewDismissalStartsAFreshWindow() throws {
        let now = Date()
        try subscriptionRepository.recordPaywallDismissed(now: now)
        try subscriptionRepository.recordPaywallShown(now: now.addingTimeInterval(60))
        try subscriptionRepository.recordPaywallShown(now: now.addingTimeInterval(120))
        XCTAssertFalse(try subscriptionRepository.isWithinPaywallFrequencyCap(now: now.addingTimeInterval(120)))

        let laterDismissal = now.addingTimeInterval(180)
        try subscriptionRepository.recordPaywallDismissed(now: laterDismissal)

        XCTAssertTrue(try subscriptionRepository.isWithinPaywallFrequencyCap(now: laterDismissal.addingTimeInterval(60)), "a fresh dismissal resets the count")
    }
}
