//
//  SubscriptionPlan.swift
//  Arcanora
//
//  App-owned representation of a purchasable plan — the paywall UI and `PaywallViewModel`
//  depend on this, never on RevenueCat's `Package`/`StoreProduct` types directly, so they
//  stay testable without the SDK and so RevenueCat stays an implementation detail confined
//  to `RevenueCatEntitlementService`.
//

import Foundation

struct SubscriptionPlan: Identifiable, Equatable {
    enum Kind: Equatable {
        case monthly
        case annual
        case lifetime
        case other
    }

    let id: String
    let kind: Kind
    let localizedTitle: String
    let priceString: String
    /// Only meaningful for `.annual` — the per-month equivalent, stated honestly
    /// alongside the full price (§14.3 step 3: "Default plan selection: Annual, with its
    /// monthly-equivalent price stated honestly alongside it").
    let monthlyEquivalentPriceString: String?
    /// e.g. "7 days free, then $47.99/year" — `nil` when the plan has no introductory
    /// offer configured in App Store Connect.
    let introOfferDescription: String?
}
