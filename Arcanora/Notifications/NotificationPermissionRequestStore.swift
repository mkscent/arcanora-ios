//
//  NotificationPermissionRequestStore.swift
//  Arcanora
//
//  §15 step 2: the 14-day re-ask cooldown, tracked device-locally — same UserDefaults-flag
//  pattern as `ViewedReadingStore`. A UX-pacing convenience, not user data proper, so it
//  doesn't need to sync via CloudKit the way `NotificationPreference` does.
//

import Foundation

enum NotificationPermissionRequestStore {
    private static let key = "arcanora.notifications.lastPermissionRequestAt"

    static var lastRequestedAt: Date? {
        get { UserDefaults.standard.object(forKey: key) as? Date }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
}

enum NotificationPermissionReAskPolicy {
    static let reAskInterval: TimeInterval = 14 * 24 * 60 * 60

    /// `false` if never asked before (there's nothing to "re-ask" yet — the first ask
    /// happens through file 07's onboarding flow, not this policy) or if the cooldown
    /// hasn't elapsed. Callers must also only invoke this from a genuine contextual entry
    /// point (§15 step 2) — this type has no way to enforce *that* half on its own.
    static func canReAsk(lastRequestedAt: Date?, now: Date) -> Bool {
        guard let lastRequestedAt else { return false }
        return now.timeIntervalSince(lastRequestedAt) >= reAskInterval
    }
}
