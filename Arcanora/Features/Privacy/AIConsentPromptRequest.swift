//
//  AIConsentPromptRequest.swift
//  Arcanora
//
//  §17.1/file 18 step 1: produced by `AIContextBuilder.consentPromptNeeded(for:)` at the
//  first moment either layer would actually have something to send — never shown
//  speculatively, never bundled into one question.
//

import Foundation

struct AIConsentPromptRequest: Equatable, Identifiable {
    let needsHistoryDecision: Bool
    let needsJournalDecision: Bool
    var id: String { "\(needsHistoryDecision)-\(needsJournalDecision)" }
}
