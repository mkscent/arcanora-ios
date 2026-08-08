//
//  LocalOnlyMessageStore.swift
//  Arcanora
//
//  §16.5/file 13 step 9: the "your readings are saved on this device, sign in to iCloud to
//  keep them across devices" message shows exactly once, at the very first journal save,
//  never again. Same UserDefaults-flag pattern as `ViewedReadingStore` — a UX convenience,
//  not user data, so it never needs to sync and a false negative on a second device is
//  harmless.
//

import Foundation

enum LocalOnlyMessageStore {
    private static let key = "arcanora.journal.hasShownLocalOnlyMessage"

    static var hasShown: Bool {
        UserDefaults.standard.bool(forKey: key)
    }

    static func markShown() {
        UserDefaults.standard.set(true, forKey: key)
    }
}
