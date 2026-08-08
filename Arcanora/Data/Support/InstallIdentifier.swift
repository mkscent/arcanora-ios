//
//  InstallIdentifier.swift
//  Arcanora
//
//  A per-device, per-install pseudonymous ID for analytics only (§9.4, §16.1, §17.1).
//  Deliberately kept out of the CloudKit-synced Core Data store: analytics must stay
//  unlinked from the iCloud identity, and this ID is scoped to one install — syncing it
//  via CloudKit would leak it across a user's devices, which defeats the point. File 18
//  governs how this ID may be used (events only, never content).
//

import Foundation

enum InstallIdentifier {
    private static let defaultsKey = "arcanora.installID"

    static let current: UUID = {
        if let stored = UserDefaults.standard.string(forKey: defaultsKey), let uuid = UUID(uuidString: stored) {
            return uuid
        }
        let generated = UUID()
        UserDefaults.standard.set(generated.uuidString, forKey: defaultsKey)
        return generated
    }()
}
