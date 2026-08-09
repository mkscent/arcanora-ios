//
//  RevenueCatEntitlementService.swift
//  Arcanora
//
//  §16.2: StoreKit 2 (via RevenueCat) does the purchasing and receipt validation;
//  RevenueCat's servers are the "server-side receipt validation" the PRD requires — this
//  app never trusts a client-only entitlement check for granting premium access. This is
//  the *only* file that imports RevenueCat — every other type in the app depends on the
//  app-owned `SubscriptionTier`/`SubscriptionPlan`/`EntitlementSyncing` instead, matching
//  how `PersistenceController` is the only file that talks to CloudKit directly.
//

import Foundation
import RevenueCat

protocol EntitlementSyncing {
    /// Fetches fresh entitlement state from RevenueCat when reachable and writes it to
    /// the local cache (`SubscriptionRepository`). Silent no-op when unreachable — the
    /// cache's own 7-day staleness rule (file 16 step 4) is evaluated separately, at app
    /// launch, not by this method.
    func syncEntitlement() async

    @discardableResult
    func restorePurchases() async throws -> SubscriptionTier

    @discardableResult
    func purchase(_ plan: SubscriptionPlan) async throws -> SubscriptionTier

    func fetchAvailablePlans() async throws -> [SubscriptionPlan]
}

enum EntitlementSyncError: Error {
    case planNotFound
}

final class RevenueCatEntitlementService: EntitlementSyncing {
    /// TODO: confirm this matches the entitlement identifier configured in the RevenueCat
    /// dashboard (App Store Connect product configuration is explicitly out of scope for
    /// this file — external coordination required per the implementation brief).
    static let entitlementIdentifier = "premium"

    private let subscriptionRepository: SubscriptionRepository
    private var latestOfferingPackages: [String: Package] = [:]

    init(subscriptionRepository: SubscriptionRepository) {
        self.subscriptionRepository = subscriptionRepository
    }

    /// Call once, at app launch, before anything reads entitlement state — mirrors
    /// `PersistenceController`'s own one-time setup pattern.
    static func configure(apiKey: String) {
        Purchases.logLevel = .warn
        Purchases.configure(withAPIKey: apiKey)
    }

    func syncEntitlement() async {
        guard let customerInfo = try? await Purchases.shared.customerInfo() else { return }
        apply(customerInfo)
    }

    @discardableResult
    func restorePurchases() async throws -> SubscriptionTier {
        let customerInfo = try await Purchases.shared.restorePurchases()
        return apply(customerInfo)
    }

    @discardableResult
    func purchase(_ plan: SubscriptionPlan) async throws -> SubscriptionTier {
        guard let package = latestOfferingPackages[plan.id] else {
            throw EntitlementSyncError.planNotFound
        }
        let result = try await Purchases.shared.purchase(package: package)
        return apply(result.customerInfo)
    }

    func fetchAvailablePlans() async throws -> [SubscriptionPlan] {
        let offerings = try await Purchases.shared.offerings()
        guard let current = offerings.current else { return [] }

        latestOfferingPackages = Dictionary(uniqueKeysWithValues: current.availablePackages.map { ($0.identifier, $0) })
        return current.availablePackages.map(Self.plan(from:))
    }

    // MARK: - Mapping

    @discardableResult
    private func apply(_ customerInfo: CustomerInfo) -> SubscriptionTier {
        let entitlement = customerInfo.entitlements[Self.entitlementIdentifier]
        let tier: SubscriptionTier = (entitlement?.isActive ?? false) ? .premium : .free
        try? subscriptionRepository.updateFromValidatedEntitlement(
            tier: tier,
            source: "revenuecat",
            expiresAt: entitlement?.expirationDate,
            validatedAt: Date()
        )
        return tier
    }

    private static func plan(from package: Package) -> SubscriptionPlan {
        let product = package.storeProduct
        let kind = Self.kind(for: package.packageType)

        var monthlyEquivalent: String?
        if kind == .annual, let formatter = product.priceFormatter {
            let perMonth = (product.price as NSDecimalNumber).dividing(by: 12)
            monthlyEquivalent = formatter.string(from: perMonth)
        }

        var introDescription: String?
        if let intro = product.introductoryDiscount, intro.price == 0 {
            let days = Self.approximateDays(for: intro.subscriptionPeriod)
            introDescription = "\(days) days free, then \(product.localizedPriceString)"
        }

        return SubscriptionPlan(
            id: package.identifier,
            kind: kind,
            localizedTitle: product.localizedTitle,
            priceString: product.localizedPriceString,
            monthlyEquivalentPriceString: monthlyEquivalent,
            introOfferDescription: introDescription
        )
    }

    private static func kind(for packageType: PackageType) -> SubscriptionPlan.Kind {
        switch packageType {
        case .monthly: return .monthly
        case .annual: return .annual
        case .lifetime: return .lifetime
        default: return .other
        }
    }

    private static func approximateDays(for period: SubscriptionPeriod) -> Int {
        switch period.unit {
        case .day: return period.value
        case .week: return period.value * 7
        case .month: return period.value * 30
        case .year: return period.value * 365
        @unknown default: return period.value
        }
    }
}
