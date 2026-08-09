//
//  SubscriptionRemoteConfig.swift
//  Arcanora
//
//  Step 8: [DECISION D-6] (payment-gated trial) and [DECISION D-7] (whether a lifetime
//  tier exists) must be toggle-able without a re-release, not hard-coded assumptions.
//  There's no remote-config backend in this codebase (no server exists for it — the
//  backend is scoped to content/AI-gateway/analytics only, per §16.3), so this is the
//  seam: a protocol with a value-returning default, so a real fetched-config source
//  (RevenueCat's own remote settings, a lightweight JSON fetch, etc.) can be substituted
//  later without any call site changing.
//

import Foundation

protocol SubscriptionRemoteConfigProviding {
    /// [DECISION D-6]. Recommendation: `true` — a gated 7-day trial converts ~40–55% vs.
    /// 15–25% non-gated, and caps free-tier AI spend that would otherwise be unbounded
    /// across every trial start.
    var isTrialPaymentGated: Bool { get }

    /// [DECISION D-7]. Recommendation: `false` by default — only offer a lifetime tier in
    /// a capped launch window with break-even explicitly modelled against inference cost.
    /// Never ship an uncapped lifetime tier; that's called out as a real hazard against
    /// recurring AI cost, not a style preference.
    var isLifetimeTierOffered: Bool { get }
}

struct DefaultSubscriptionRemoteConfig: SubscriptionRemoteConfigProviding {
    let isTrialPaymentGated: Bool = true
    let isLifetimeTierOffered: Bool = false
}
