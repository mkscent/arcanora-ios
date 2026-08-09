//
//  AIRequestPayload.swift
//  Arcanora
//
//  §9.2's 6-layer context payload (the implementation brief's step-1 bullet list names 6
//  layers — System, Reading, User profile, Card reference, History, Journal — even though
//  its own goal line says "5"; the PRD table and the detailed bullets agree on 6, so this
//  follows those). File 10 (AI gateway) is the eventual consumer; this file only builds it.
//

import Foundation

struct AIRequestPayload: Equatable {
    let system: String
    let cardReference: String
    let reading: String
    let userProfile: String
    /// Present only when history gating (§9.2) passes and history consent is granted
    /// (§17.1, split by file 18); omitted entirely otherwise — never a partial/weaker
    /// version.
    let history: String?
    /// Present only when journal gating passes and journal consent is granted — entirely
    /// independent of the history layer/consent above (file 18); omitted otherwise.
    let journal: String?

    /// System + Card reference lead every payload, in this fixed order, so the shared
    /// prefix is stable for provider-side prefix caching (§9.2) — layers are never
    /// reordered per-request, even when a layer is empty.
    var orderedLayers: [String] {
        let optional: [String?] = [history, journal]
        return [system, cardReference, reading, userProfile] + optional.compactMap { $0 }
    }

    var serialized: String {
        orderedLayers.joined(separator: "\n\n")
    }

    /// Rough heuristic (~4 characters per token for English prose) — enough to catch
    /// budget regressions in debug builds and CI. Not a substitute for validating against
    /// the real provider's tokenizer once file 10's model is chosen; §13.4 explicitly
    /// calls that out as a post-launch validation task against real traffic, not a
    /// one-time check this file can close out on its own.
    var estimatedTokenCount: Int {
        max(1, serialized.count / 4)
    }
}
