//
//  JournalThemeExtractor.swift
//  Arcanora
//
//  §10.2 / [DECISION D-10]: journal theme extraction is the one signal source needing
//  language understanding. Shipped default is on-device (NaturalLanguage framework —
//  free, private, cruder) per the PRD's explicit recommendation: "your journal never
//  leaves your phone" outweighs marginally better theme detection. `JournalThemeExtracting`
//  is the seam an AI-gateway-based path (file 10, requires §17.1 consent) could implement
//  later as a pluggable alternative — not built here, and not the default even if it
//  existed, per the brief's own instruction not to default to the AI path.
//

import Foundation
import NaturalLanguage

protocol JournalThemeExtracting {
    /// `nil` when fewer than `InsightEngine.minimumJournalEntries` entries carry text, or
    /// when nothing clears the ≥30%-of-entries frequency threshold.
    func extractThemeCandidate(from entries: [JournalEntrySample]) -> InsightCandidate?

    /// The most frequent extracted keywords, most-frequent first — no threshold gating,
    /// used by file 15 step 6's monthly reflection aggregate (never the underlying note
    /// text, only these single-word keywords cross into that payload).
    func topThemes(from entries: [JournalEntrySample], limit: Int) -> [String]
}

final class NaturalLanguageThemeExtractor: JournalThemeExtracting {
    func extractThemeCandidate(from entries: [JournalEntrySample]) -> InsightCandidate? {
        let withText = entries.filter { !($0.noteText ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard withText.count >= InsightEngine.minimumJournalEntries else { return nil }

        var frequency: [String: Int] = [:]
        for entry in withText {
            for keyword in Self.keywords(in: entry.noteText ?? "") {
                frequency[keyword, default: 0] += 1
            }
        }

        guard let top = frequency.max(by: { lhs, rhs in
            lhs.value == rhs.value ? lhs.key > rhs.key : lhs.value < rhs.value
        }) else { return nil }

        let rate = Double(top.value) / Double(withText.count)
        guard rate >= InsightEngine.frequencyThreshold else { return nil }

        return InsightCandidate(
            type: .journalThemes,
            summary: "\u{201C}\(top.key.capitalized)\u{201D} comes up in \(Self.percentString(rate)) of your journal entries.",
            detail: "Based on \(withText.count) journal entries.",
            strength: rate / InsightEngine.frequencyThreshold,
            sampleSize: withText.count
        )
    }

    func topThemes(from entries: [JournalEntrySample], limit: Int) -> [String] {
        var frequency: [String: Int] = [:]
        for entry in entries {
            for keyword in Self.keywords(in: entry.noteText ?? "") {
                frequency[keyword, default: 0] += 1
            }
        }
        return frequency
            .sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }
            .prefix(limit)
            .map(\.key)
    }

    /// One de-duplicated set of common-noun keywords per entry (lowercased, length > 3 to
    /// filter short function-adjacent words a lemmatizer alone wouldn't catch) —
    /// deliberately crude, matching the brief's own description of the on-device path.
    static func keywords(in text: String) -> Set<String> {
        var results = Set<String>()
        let tagger = NLTagger(tagSchemes: [.lexicalClass])
        tagger.string = text
        tagger.enumerateTags(
            in: text.startIndex..<text.endIndex,
            unit: .word,
            scheme: .lexicalClass,
            options: [.omitPunctuation, .omitWhitespace, .omitOther]
        ) { tag, tokenRange in
            guard tag == .noun else { return true }
            let word = text[tokenRange].lowercased()
            guard word.count > 3 else { return true }
            results.insert(word)
            return true
        }
        return results
    }

    private static func percentString(_ rate: Double) -> String {
        String(format: "%.0f%%", (rate * 100).rounded())
    }
}
