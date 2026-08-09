//
//  ShareCardPosterView.swift
//  Arcanora
//
//  File 20 step 4/6: "this should look like the app, not a generic export template" —
//  reuses file 00's tokens directly (this is a main-app file, unlike the widget
//  extension's hand-copied `WidgetColor`) and step 6's wordmark, treated as a considered,
//  branded poster rather than a screenshot with a logo on it. Used both for the on-screen
//  live preview in `ShareCardView` and as `ShareCardRenderer`'s `ImageRenderer` source, so
//  what the user previews is pixel-for-pixel what gets shared.
//

import SwiftUI

struct ShareCardPosterView: View {
    let content: ShareCardContent
    /// A fixed canvas rather than `.fit`-to-content — a poster has a consistent shape
    /// regardless of how much optional content is toggled on, so it always reads as one
    /// deliberate image, never a dynamically-resized screenshot.
    static let canvasSize = CGSize(width: 1080, height: 1350)

    var body: some View {
        ZStack {
            Color.surfaceVoid

            VStack(spacing: 0) {
                Spacer(minLength: 64)
                cardsRow
                Spacer(minLength: 32)
                textContent
                Spacer(minLength: 32)
                wordmark
                Spacer(minLength: 56)
            }
            .padding(.horizontal, 72)
        }
        .frame(width: Self.canvasSize.width, height: Self.canvasSize.height)
    }

    private var cardsRow: some View {
        HStack(spacing: 24) {
            ForEach(content.cards) { card in
                VStack(spacing: 12) {
                    CardFaceView(artwork: card.artwork, isReversed: card.isReversed)
                        .frame(width: content.cards.count > 1 ? 200 : 320)
                    if let label = card.positionLabel, content.cards.count > 1 {
                        Text(label)
                            .overlineStyle()
                            .foregroundStyle(Color.textTertiary)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var textContent: some View {
        VStack(spacing: 20) {
            Text(cardNameLine)
                .font(.ritual)
                .foregroundStyle(Color.textPrimary)
                .multilineTextAlignment(.center)

            if let meaning = content.traditionalMeaning, !meaning.isEmpty {
                Text(meaning)
                    .font(.bodyRead)
                    .foregroundStyle(Color.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(4)
            }

            if let question = content.question, !question.isEmpty {
                labeledBlock(label: "Question", text: question)
            }
            if let journalNote = content.journalNote, !journalNote.isEmpty {
                labeledBlock(label: "Journal", text: journalNote)
            }
            if let aiInterpretation = content.aiInterpretation, !aiInterpretation.isEmpty {
                labeledBlock(label: "Interpretation", text: aiInterpretation)
            }
        }
    }

    private var cardNameLine: String {
        content.cards.map { $0.isReversed ? "\($0.name), reversed" : $0.name }.joined(separator: " · ")
    }

    private func labeledBlock(label: String, text: String) -> some View {
        VStack(spacing: 8) {
            Text(label)
                .overlineStyle()
                .foregroundStyle(Color.textTertiary)
            Text(text)
                .font(.bodyRead)
                .foregroundStyle(Color.textSecondary)
                .multilineTextAlignment(.center)
                .lineLimit(5)
        }
    }

    // MARK: - Wordmark (step 6 — every share asset carries it)

    private var wordmark: some View {
        Text("ARCANORA")
            .font(.system(size: 15, weight: .semibold))
            .tracking(4)
            .foregroundStyle(Color.textTertiary)
    }
}

#Preview {
    ShareCardPosterView(content: ShareCardContent(
        cards: [
            ShareCardCardEntry(
                id: UUID(), artwork: Image(systemName: "moon.stars.fill"), name: "The Moon",
                isReversed: false, positionLabel: nil,
                traditionalMeaning: "Intuition, illusion, the space between what's known and what's felt."
            ),
        ],
        traditionalMeaning: "Intuition, illusion, the space between what's known and what's felt.",
        question: nil, journalNote: nil, aiInterpretation: nil
    ))
    .scaleEffect(0.35)
}
