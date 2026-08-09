//
//  ShareCardTests.swift
//  ArcanoraTests
//
//  Covers implementation file 20 step 5's per-item opt-in contract directly against
//  `ShareCardViewModel`/`ShareCardOptions`, independent of `ReadingFlowViewModelTests`'
//  end-to-end coverage — journal/question/AI content must never leak into the rendered
//  content unless its own toggle was actively turned on.
//

import SwiftUI
import XCTest
@testable import Arcanora

private struct StubRenderer: ShareCardRendering {
    func renderImage(content: ShareCardContent) -> UIImage? {
        UIImage()
    }
}

@MainActor
final class ShareCardTests: XCTestCase {
    private func makeCardEntry() -> ShareCardCardEntry {
        ShareCardCardEntry(
            id: UUID(), artwork: Image(systemName: "moon.stars"), name: "The Moon",
            isReversed: false, positionLabel: nil, traditionalMeaning: "Intuition and illusion."
        )
    }

    func testOptionsDefaultToTraditionalMeaningOnlyOn() {
        let options = ShareCardOptions()
        XCTAssertTrue(options.includeTraditionalMeaning)
        XCTAssertFalse(options.includeQuestion)
        XCTAssertFalse(options.includeJournalNote)
        XCTAssertFalse(options.includeAIInterpretation)
    }

    func testContentOmitsEveryOptionalFieldUntilItsOwnToggleIsEnabled() {
        let viewModel = ShareCardViewModel(
            cards: [makeCardEntry()],
            question: "What should I focus on?",
            journalNote: "A private note.",
            aiInterpretation: "The AI's take.",
            renderer: StubRenderer()
        )

        // Default state: only card + traditional meaning.
        XCTAssertNotNil(viewModel.content.traditionalMeaning)
        XCTAssertNil(viewModel.content.question)
        XCTAssertNil(viewModel.content.journalNote)
        XCTAssertNil(viewModel.content.aiInterpretation)

        var options = viewModel.options
        options.includeQuestion = true
        viewModel.setOptions(options)
        XCTAssertNotNil(viewModel.content.question)
        XCTAssertNil(viewModel.content.journalNote, "enabling one toggle must not enable the others")
        XCTAssertNil(viewModel.content.aiInterpretation)

        options.includeJournalNote = true
        options.includeAIInterpretation = true
        options.includeTraditionalMeaning = false
        viewModel.setOptions(options)
        XCTAssertNotNil(viewModel.content.journalNote)
        XCTAssertNotNil(viewModel.content.aiInterpretation)
        XCTAssertNil(viewModel.content.traditionalMeaning, "traditional meaning can be turned back off too")
    }

    func testContentHasNothingToLeakWhenTheReadingHasNoOptionalSourceContent() {
        // An unsaved reading with no question, no journal entry yet, no completed AI
        // interpretation — every optional field must stay nil even if a toggle were
        // somehow on, since there's nothing to include.
        let viewModel = ShareCardViewModel(
            cards: [makeCardEntry()], question: nil, journalNote: nil, aiInterpretation: nil,
            renderer: StubRenderer()
        )
        var options = viewModel.options
        options.includeQuestion = true
        options.includeJournalNote = true
        options.includeAIInterpretation = true
        viewModel.setOptions(options)

        XCTAssertNil(viewModel.content.question)
        XCTAssertNil(viewModel.content.journalNote)
        XCTAssertNil(viewModel.content.aiInterpretation)
    }
}
