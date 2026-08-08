//
//  ViewedReadingStore.swift
//  Arcanora
//
//  Home's "Continue" row needs to know whether a reading's interpretation screen was ever
//  reached (§7.3). `Reading` is deliberately immutable after creation (§8.1/§11.2) — it
//  cannot carry a "viewed" flag itself — so this tracks it separately, device-locally. It
//  is a UX convenience, not user data: unlike `Reading`, it never needs to sync, and a
//  reading that reads as "unviewed" on a second device after a first-device view is a
//  harmless false positive, not a correctness bug.
//

import Foundation

enum ViewedReadingStore {
    private static let defaultsKey = "arcanora.readings.viewedIDs"

    static func markViewed(_ readingID: UUID) {
        var ids = viewedIDs()
        guard ids.insert(readingID.uuidString).inserted else { return }
        UserDefaults.standard.set(Array(ids), forKey: defaultsKey)
    }

    static func isViewed(_ readingID: UUID) -> Bool {
        viewedIDs().contains(readingID.uuidString)
    }

    private static func viewedIDs() -> Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: defaultsKey) ?? [])
    }
}
