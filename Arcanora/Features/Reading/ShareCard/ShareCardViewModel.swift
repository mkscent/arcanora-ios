//
//  ShareCardViewModel.swift
//  Arcanora
//
//  File 20 steps 4-5: assembles everything a share card *could* show from a completed
//  reading, and lets `ShareCardView`'s toggles decide what actually renders. Built fresh
//  each time the share sheet opens (mirrors `ReadingFlowViewModel.makeConversationViewModel()`'s
//  own on-demand construction), seeded with whatever's already on screen (the AI
//  interpretation text) rather than re-deriving it.
//

import Combine
import SwiftUI

struct ShareCardCardEntry: Identifiable {
    let id: UUID
    let artwork: Image
    let name: String
    let isReversed: Bool
    let positionLabel: String?
    let traditionalMeaning: String
}

@MainActor
final class ShareCardViewModel: ObservableObject, Identifiable {
    let id = UUID()
    @Published var options = ShareCardOptions()
    @Published private(set) var renderedImage: UIImage?

    let cards: [ShareCardCardEntry]
    let question: String?
    let journalNote: String?
    let aiInterpretation: String?

    private let renderer: ShareCardRendering

    init(
        cards: [ShareCardCardEntry],
        question: String?,
        journalNote: String?,
        aiInterpretation: String?,
        renderer: ShareCardRendering = OnDeviceShareCardRenderer()
    ) {
        self.cards = cards
        self.question = question
        self.journalNote = journalNote
        self.aiInterpretation = aiInterpretation
        self.renderer = renderer
        render()
    }

    /// Only content the current reading actually has *and* the user has actively enabled
    /// — never assumes a toggle means content exists (an unsaved reading has no journal
    /// note yet, for instance).
    var content: ShareCardContent {
        ShareCardContent(
            cards: cards,
            traditionalMeaning: options.includeTraditionalMeaning ? cards.first?.traditionalMeaning : nil,
            question: options.includeQuestion ? question : nil,
            journalNote: options.includeJournalNote ? journalNote : nil,
            aiInterpretation: options.includeAIInterpretation ? aiInterpretation : nil
        )
    }

    func setOptions(_ newOptions: ShareCardOptions) {
        options = newOptions
        render()
    }

    private func render() {
        renderedImage = renderer.renderImage(content: content)
    }
}

struct ShareCardContent {
    let cards: [ShareCardCardEntry]
    let traditionalMeaning: String?
    let question: String?
    let journalNote: String?
    let aiInterpretation: String?
}
