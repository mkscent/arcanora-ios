//
//  SubscriptionRepository.swift
//  Arcanora
//
//  §16.1/§16.2: `Subscription` is server-validated (StoreKit 2 + RevenueCat), not
//  CloudKit-authored content like readings/journal — this repository is the one place
//  that writes the *cached* result of that validation locally, and the one place that
//  reads whether the cache has gone stale. `RevenueCatEntitlementService` is the only
//  caller that should ever call `updateFromValidatedEntitlement` — everything else in the
//  app should only ever read through `EntitlementGate`/`SubscriptionStatusProviding`.
//

import CoreData

enum SubscriptionTier: String {
    case free
    case premium
}

protocol SubscriptionRepository {
    func currentSubscription() throws -> Subscription

    /// The only write path for entitlement *state* — always the result of a real
    /// RevenueCat/StoreKit validation, never a client-only assumption (§16.2).
    func updateFromValidatedEntitlement(tier: SubscriptionTier, source: String, expiresAt: Date?, validatedAt: Date) throws

    /// §16 step 4: cached entitlement is honored for `offlineGracePeriod` after
    /// `lastValidatedAt`; past that, degrades the *tier* back to free — never touches
    /// `Reading`/`JournalEntry`, only this one record. Returns the tier in effect after
    /// the check (so callers don't need a second read).
    @discardableResult
    func degradeToFreeIfStale(now: Date, offlineGracePeriod: TimeInterval) throws -> SubscriptionTier

    // MARK: - Paywall frequency cap (step 7)

    func recordPaywallShown(now: Date) throws
    func recordPaywallDismissed(now: Date) throws
    /// Whether the *cap* permits showing again — callers still own not calling this at
    /// disallowed moments (launch, mid-reading, etc.) or more than once per session; this
    /// only enforces the "≤2 more within 7 days of a dismissal" arithmetic.
    func isWithinPaywallFrequencyCap(now: Date) throws -> Bool
}

final class CoreDataSubscriptionRepository: SubscriptionRepository {
    static let paywallFrequencyCapWindow: TimeInterval = 7 * 24 * 60 * 60
    static let paywallFrequencyCapMaxAdditionalViews: Int32 = 2

    private let context: NSManagedObjectContext
    private let userRepository: UserRepository

    init(context: NSManagedObjectContext, userRepository: UserRepository) {
        self.context = context
        self.userRepository = userRepository
    }

    func currentSubscription() throws -> Subscription {
        let user = try userRepository.currentUser()
        if let subscription = user.subscription {
            return subscription
        }
        // `UserRepository.currentUser()` already creates one for every new user — this is
        // a defensive fallback, not an expected path.
        let now = Date()
        let subscription = Subscription(context: context)
        subscription.id = UUID()
        subscription.tier = SubscriptionTier.free.rawValue
        subscription.createdAt = now
        subscription.modifiedAt = now
        subscription.user = user
        try context.save()
        return subscription
    }

    func updateFromValidatedEntitlement(tier: SubscriptionTier, source: String, expiresAt: Date?, validatedAt: Date) throws {
        let subscription = try currentSubscription()
        subscription.tier = tier.rawValue
        subscription.source = source
        subscription.expiresAt = expiresAt
        subscription.lastValidatedAt = validatedAt
        subscription.modifiedAt = validatedAt
        try context.save()
    }

    @discardableResult
    func degradeToFreeIfStale(now: Date, offlineGracePeriod: TimeInterval) throws -> SubscriptionTier {
        let subscription = try currentSubscription()
        guard subscription.tier == SubscriptionTier.premium.rawValue else {
            return SubscriptionTier(rawValue: subscription.tier ?? "free") ?? .free
        }
        guard let lastValidatedAt = subscription.lastValidatedAt else {
            // Premium with no validation timestamp at all shouldn't be reachable (every
            // write path sets one), but fail safe toward "not entitled" rather than trust
            // an unvalidated premium flag indefinitely.
            subscription.tier = SubscriptionTier.free.rawValue
            subscription.modifiedAt = now
            try context.save()
            return .free
        }
        guard now.timeIntervalSince(lastValidatedAt) > offlineGracePeriod else {
            return .premium
        }
        subscription.tier = SubscriptionTier.free.rawValue
        subscription.modifiedAt = now
        try context.save()
        return .free
    }

    // MARK: - Paywall frequency cap

    func recordPaywallShown(now: Date) throws {
        let subscription = try currentSubscription()
        guard let dismissedAt = subscription.paywallLastDismissedAt,
              now.timeIntervalSince(dismissedAt) <= Self.paywallFrequencyCapWindow
        else {
            // No active cap window — a view outside any 7-day dismissal window doesn't
            // count against anything.
            return
        }
        subscription.paywallViewsSinceDismissal += 1
        subscription.modifiedAt = now
        try context.save()
    }

    func recordPaywallDismissed(now: Date) throws {
        let subscription = try currentSubscription()
        subscription.paywallLastDismissedAt = now
        subscription.paywallViewsSinceDismissal = 0
        subscription.modifiedAt = now
        try context.save()
    }

    func isWithinPaywallFrequencyCap(now: Date) throws -> Bool {
        let subscription = try currentSubscription()
        guard let dismissedAt = subscription.paywallLastDismissedAt else { return true }
        guard now.timeIntervalSince(dismissedAt) <= Self.paywallFrequencyCapWindow else { return true }
        return subscription.paywallViewsSinceDismissal < Self.paywallFrequencyCapMaxAdditionalViews
    }
}
