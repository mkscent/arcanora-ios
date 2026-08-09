//
//  CardDetailView.swift
//  Arcanora
//
//  §7.7 step 2: long-form editorial page, not a spec sheet — artwork, name, essay-style
//  description, upright/reversed meanings, contextual meanings, symbolism/element/
//  astrology/numerology, related cards. All long-form text uses the Reading serif
//  (`bodyRead`, file 00) — a deliberate quality decision per the PRD, never substituted.
//  Zero gating logic: every section renders on every tier.
//

import SwiftUI

struct CardDetailView: View {
    @ObservedObject var viewModel: CardDetailViewModel
    let contentRepository: ContentRepository
    let favouriteRepository: CardFavouriteRepository
    var onSelectRelatedCard: ((Card) -> Void)?
    var onPaywallTriggered: ((String) -> Void)?

    @State private var isPresentingReadingFlow = false
    @State private var oneCardSpread: Spread?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.space32) {
                artworkSection
                if let meaning = viewModel.meaning {
                    essaySection(meaning)
                    orientationMeanings(meaning)
                    contextualMeanings(meaning)
                    symbolismSection(meaning)
                    if !viewModel.relatedCards.isEmpty {
                        relatedCardsSection
                    }
                } else {
                    EmptyStateView(message: "This card's full entry is still on its way.")
                }
                actionsSection
            }
            .padding(Spacing.screenMargin)
        }
        .background(Color.surfaceVoid.ignoresSafeArea())
        .navigationTitle(viewModel.card.name ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if oneCardSpread == nil {
                oneCardSpread = try? contentRepository.spread(slug: "one-card")
            }
        }
        .fullScreenCover(isPresented: $isPresentingReadingFlow) {
            presentedReadingFlow
        }
    }

    // MARK: - Artwork / name

    private var artworkSection: some View {
        VStack(spacing: Spacing.space16) {
            CardFaceView(
                artwork: CardArtworkResolver.image(assetName: viewModel.card.imageAssetName),
                name: viewModel.card.name,
                artworkDescription: viewModel.meaning?.artworkDescription
            )
            .frame(maxWidth: 260)
            .frame(maxWidth: .infinity)
            Text(viewModel.card.name ?? "")
                .font(.ritual)
                .foregroundStyle(Color.textPrimary)
                .frame(maxWidth: .infinity, alignment: .center)
                .accessibilityHidden(true)
        }
    }

    // MARK: - Essay-style description

    private func essaySection(_ meaning: CardMeaning) -> some View {
        InterpretationBlockShell {
            Text(meaning.longDescription ?? "")
        }
    }

    // MARK: - Upright / reversed

    private func orientationMeanings(_ meaning: CardMeaning) -> some View {
        VStack(alignment: .leading, spacing: Spacing.space24) {
            labeledSection("Upright") {
                Text(meaning.uprightMeaning ?? "").font(.bodyRead).foregroundStyle(Color.textPrimary)
            }
            labeledSection("Reversed") {
                Text(meaning.reversedMeaning ?? "").font(.bodyRead).foregroundStyle(Color.textPrimary)
            }
        }
    }

    // MARK: - Contextual meanings

    private func contextualMeanings(_ meaning: CardMeaning) -> some View {
        VStack(alignment: .leading, spacing: Spacing.space24) {
            labeledSection("Love") { Text(meaning.love ?? "").font(.bodyRead).foregroundStyle(Color.textSecondary) }
            labeledSection("Career") { Text(meaning.career ?? "").font(.bodyRead).foregroundStyle(Color.textSecondary) }
            labeledSection("Money") { Text(meaning.money ?? "").font(.bodyRead).foregroundStyle(Color.textSecondary) }
            labeledSection("Personal growth") { Text(meaning.personalGrowth ?? "").font(.bodyRead).foregroundStyle(Color.textSecondary) }
            labeledSection("Spirituality") { Text(meaning.spirituality ?? "").font(.bodyRead).foregroundStyle(Color.textSecondary) }
        }
    }

    // MARK: - Symbolism / element / astrology / numerology

    private func symbolismSection(_ meaning: CardMeaning) -> some View {
        VStack(alignment: .leading, spacing: Spacing.space24) {
            labeledSection("Symbolism") { Text(meaning.symbolism ?? "").font(.bodyRead).foregroundStyle(Color.textSecondary) }

            HStack(spacing: Spacing.space24) {
                factColumn(label: "Element", value: meaning.element)
                factColumn(label: "Astrology", value: meaning.astrologicalAssociation)
                factColumn(label: "Numerology", value: meaning.numerology)
            }
        }
    }

    private func factColumn(label: String, value: String?) -> some View {
        VStack(alignment: .leading, spacing: Spacing.space4) {
            Text(label).overlineStyle().foregroundStyle(Color.textTertiary)
            Text(value ?? "\u{2014}").font(.bodyUI).foregroundStyle(Color.textPrimary)
        }
    }

    // MARK: - Related cards (push, not modal)

    private var relatedCardsSection: some View {
        labeledSection("Related cards") {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Spacing.space16) {
                    ForEach(viewModel.relatedCards, id: \.id) { related in
                        Button {
                            onSelectRelatedCard?(related)
                        } label: {
                            VStack(spacing: Spacing.space4) {
                                CardFaceView(
                                    artwork: CardArtworkResolver.image(assetName: related.imageAssetName),
                                    name: related.name,
                                    artworkDescription: relatedCardArtworkDescription(for: related)
                                )
                                .frame(width: 90)
                                Text(related.name ?? "")
                                    .font(.caption)
                                    .foregroundStyle(Color.textPrimary)
                                    .lineLimit(1)
                                    .accessibilityHidden(true)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: - Actions

    private var actionsSection: some View {
        VStack(spacing: Spacing.space12) {
            PrimaryButton(title: "Read with this card") {
                isPresentingReadingFlow = true
            }
            .disabled(oneCardSpread == nil)

            SecondaryButton(title: viewModel.isFavourite ? "Favourited" : "Favourite") {
                viewModel.toggleFavourite()
            }

            VStack(spacing: Spacing.space4) {
                SecondaryButton(title: "Learn this card") {}
                    .disabled(true)
                Text("Coming in a future update.")
                    .font(.caption)
                    .foregroundStyle(Color.textTertiary)
            }
        }
    }

    @ViewBuilder
    private var presentedReadingFlow: some View {
        if let oneCardSpread, let flowView = ReadingFlowView(
            entryContext: .seededCard(viewModel.card, oneCardSpread),
            onPaywallTriggered: onPaywallTriggered,
            onExit: { isPresentingReadingFlow = false }
        ) {
            flowView
        } else {
            VStack(spacing: Spacing.space16) {
                Text("Getting things ready…")
                    .font(.bodyRead)
                    .foregroundStyle(Color.textSecondary)
                SecondaryButton(title: "Close") { isPresentingReadingFlow = false }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.surfaceVoid.ignoresSafeArea())
        }
    }

    private func relatedCardArtworkDescription(for card: Card) -> String? {
        guard let cardID = card.id, let deckID = viewModel.deck.id else { return nil }
        return (try? contentRepository.cardMeaning(cardID: cardID, deckID: deckID, locale: "en"))?.artworkDescription
    }

    private func labeledSection(_ label: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Spacing.space8) {
            Text(label).overlineStyle().foregroundStyle(Color.textTertiary)
            content()
        }
    }
}
