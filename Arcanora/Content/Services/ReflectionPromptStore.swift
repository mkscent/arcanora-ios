//
//  ReflectionPromptStore.swift
//  Arcanora
//
//  The reflection-prompt pool (§7.4/§9.5) is shared static content, not user data — it has
//  no Core Data entity and never touches CloudKit, the same reasoning §16.1 applies to
//  card content generally. Small enough (≈200 short strings) to live in UserDefaults
//  rather than a cache file.
//

import Foundation

enum ReflectionPromptStore {
    private static let defaultsKey = "arcanora.content.reflectionPrompts"

    static func save(_ payload: ReflectionPromptsPayload) {
        guard let data = try? JSONEncoder().encode(payload) else { return }
        UserDefaults.standard.set(data, forKey: defaultsKey)
    }

    static func load() -> ReflectionPromptsPayload? {
        guard let data = UserDefaults.standard.data(forKey: defaultsKey) else { return nil }
        return try? JSONDecoder().decode(ReflectionPromptsPayload.self, from: data)
    }

    static func randomPrompt() -> String? {
        load()?.prompts.randomElement()
    }
}
