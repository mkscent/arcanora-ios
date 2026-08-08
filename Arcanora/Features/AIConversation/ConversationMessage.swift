//
//  ConversationMessage.swift
//  Arcanora
//
//  The view-facing message model — decoupled from `AIMessage` (Core Data) the same way
//  other features map managed objects to plain structs before they reach SwiftUI.
//

import Foundation

struct ConversationMessage: Identifiable, Equatable {
    let id: UUID
    let role: AIMessageRole
    var content: String
    let createdAt: Date
}

/// Step 4's "the user types a request for one" half of the clarification-card trigger —
/// the other half is the explicit chip tap, which needs no detection at all. This is a
/// deliberately simple placeholder: a real implementation would likely let the model
/// itself signal intent (file 10's contract has no such signal today), but a client-side
/// phrase match is honest, testable, and good enough to ship the flow now.
enum ClarificationCardIntentDetector {
    private static let phrases = [
        "draw a clarif", "clarifying card", "draw another card", "pull another card",
        "one more card", "draw a card", "clarification card",
    ]

    static func matches(_ text: String) -> Bool {
        let normalized = text.lowercased()
        return phrases.contains { normalized.contains($0) }
    }
}
