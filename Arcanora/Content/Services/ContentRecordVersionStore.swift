//
//  ContentRecordVersionStore.swift
//  Arcanora
//
//  Tracks the last-applied version of every manifest record by ID, shared by
//  `ContentLoader` (bundled load) and `ContentUpdateService` (delta update) so neither
//  re-applies — or, for the update service, re-downloads — a record the other already
//  brought current.
//

import Foundation

enum ContentRecordVersionStore {
    private static let defaultsKey = "arcanora.content.recordVersions"

    static func load() -> [String: String] {
        guard let data = UserDefaults.standard.data(forKey: defaultsKey) else { return [:] }
        return (try? JSONDecoder().decode([String: String].self, from: data)) ?? [:]
    }

    static func merge(_ updates: [String: String]) {
        guard !updates.isEmpty else { return }
        var current = load()
        for (key, value) in updates {
            current[key] = value
        }
        guard let data = try? JSONEncoder().encode(current) else { return }
        UserDefaults.standard.set(data, forKey: defaultsKey)
    }
}
