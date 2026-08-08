//
//  ReflectionPromptsPayload.swift
//  Arcanora
//
//  The curated reflection-prompt pool (§7.4/§9.5) — generic, not card-specific, so it
//  ships as one file per locale rather than one per card.
//

import Foundation

struct ReflectionPromptsPayload: Codable, Equatable {
    let locale: String
    let prompts: [String]
}
