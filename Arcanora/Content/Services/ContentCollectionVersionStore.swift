//
//  ContentCollectionVersionStore.swift
//  Arcanora
//
//  Tracks the last-applied *collection*-level version (cardContentVersion, spreadsVersion,
//  reflectionPromptsVersion) for `ContentUpdateService`. Separate from
//  `ContentRecordVersionStore`, which tracks per-manifest-record versions for the bundled
//  loader — the live Content API only exposes collection-granularity deltas (§1.1's coarser
//  granularity), so that's what the network path diffs against.
//

import Foundation

enum ContentCollectionVersionStore {
    enum Key: String {
        case cardMeanings, spreads, reflectionPrompts
    }

    private static let defaultsKey = "arcanora.content.collectionVersions"

    static func load() -> [String: String] {
        guard let data = UserDefaults.standard.data(forKey: defaultsKey) else { return [:] }
        return (try? JSONDecoder().decode([String: String].self, from: data)) ?? [:]
    }

    static func merge(_ updates: [Key: String]) {
        guard !updates.isEmpty else { return }
        var current = load()
        for (key, value) in updates {
            current[key.rawValue] = value
        }
        guard let data = try? JSONEncoder().encode(current) else { return }
        UserDefaults.standard.set(data, forKey: defaultsKey)
    }
}
