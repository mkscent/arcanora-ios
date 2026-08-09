//
//  ShareCardOptions.swift
//  Arcanora
//
//  File 20 step 5: card artwork + name (+ traditional meaning) are the only
//  default-visible content — journal notes, questions, and AI interpretations are never
//  included by default and each requires its own explicit, actively-enabled toggle.
//

import Foundation

struct ShareCardOptions: Equatable {
    var includeTraditionalMeaning = true
    var includeQuestion = false
    var includeJournalNote = false
    var includeAIInterpretation = false
}
