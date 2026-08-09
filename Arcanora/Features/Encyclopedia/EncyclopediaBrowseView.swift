//
//  EncyclopediaBrowseView.swift
//  Arcanora
//
//  §7.7 step 1: three browse modes over the full 78-card set, presented as a grid of
//  `CardFaceView` at the fixed 1:1.72 aspect ratio (file 00) — the artwork is the primary
//  navigation surface, not a text list. Zero gating logic anywhere in this file.
//

import CoreData
import SwiftUI

struct EncyclopediaBrowseView: View {
    @ObservedObject var viewModel: EncyclopediaViewModel
    let contentRepository: ContentRepository
    let favouriteRepository: CardFavouriteRepository
    var onPaywallTriggered: ((String) -> Void)?

    @State private var selectedCard: Card?

    private let columns = [GridItem(.adaptive(minimum: 100), spacing: Spacing.space16)]

    var body: some View {
        NavigationStack {
            VStack(spacing: Spacing.space16) {
                Picker("Browse", selection: $viewModel.browseMode) {
                    ForEach(EncyclopediaBrowseMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, Spacing.screenMargin)

                content
            }
            .padding(.top, Spacing.space12)
            .background(Color.surfaceVoid.ignoresSafeArea())
            .navigationTitle("Encyclopedia")
            .navigationDestination(item: $selectedCard) { card in
                CardDetailView(
                    viewModel: CardDetailViewModel(
                        card: card, deck: viewModel.deck,
                        contentRepository: contentRepository, favouriteRepository: favouriteRepository
                    ),
                    contentRepository: contentRepository,
                    favouriteRepository: favouriteRepository,
                    onSelectRelatedCard: { selectedCard = $0 },
                    onPaywallTriggered: onPaywallTriggered
                )
            }
        }
        .onAppear { viewModel.load() }
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.browseMode {
        case .majorArcana:
            cardGrid(viewModel.majorArcanaCards)

        case .bySuit:
            VStack(spacing: Spacing.space12) {
                suitPicker
                cardGrid(viewModel.cardsForSelectedSuit)
            }

        case .search:
            VStack(spacing: Spacing.space12) {
                searchField
                if viewModel.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    EmptyStateView(message: "Search all 78 cards by name.")
                } else if viewModel.searchResults.isEmpty {
                    EmptyStateView(message: "Nothing matches \u{201C}\(viewModel.searchQuery)\u{201D} yet \u{2014} try another name.")
                } else {
                    cardGrid(viewModel.searchResults)
                }
            }
        }
    }

    private var suitPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Spacing.space8) {
                ForEach(viewModel.suits, id: \.self) { suit in
                    let isSelected = viewModel.selectedSuit == suit
                    Button {
                        viewModel.selectedSuit = suit
                    } label: {
                        Text(suit.capitalized)
                            .font(.bodyUI)
                            .foregroundStyle(isSelected ? Color.surfaceVoid : Color.textPrimary)
                            .padding(.horizontal, Spacing.space16)
                            .frame(minHeight: Geometry.minTouchTarget)
                            .background(isSelected ? Color.accentGold : Color.surfaceCard)
                            .clipShape(RoundedRectangle(cornerRadius: Geometry.chipRadius, style: .continuous))
                    }
                }
            }
            .padding(.horizontal, Spacing.screenMargin)
        }
    }

    private var searchField: some View {
        TextField("Search by name", text: $viewModel.searchQuery)
            .font(.bodyUI)
            .foregroundStyle(Color.textPrimary)
            .padding(Spacing.space12)
            .background(Color.surfaceCard)
            .clipShape(RoundedRectangle(cornerRadius: Geometry.inputRadius, style: .continuous))
            .padding(.horizontal, Spacing.screenMargin)
    }

    private func cardGrid(_ cards: [Card]) -> some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: Spacing.space24) {
                ForEach(cards, id: \.id) { card in
                    Button {
                        selectedCard = card
                    } label: {
                        VStack(spacing: Spacing.space8) {
                            CardFaceView(
                                artwork: CardArtworkResolver.image(assetName: card.imageAssetName),
                                name: card.name,
                                artworkDescription: artworkDescription(for: card)
                            )
                            Text(card.name ?? "")
                                .font(.caption)
                                .foregroundStyle(Color.textPrimary)
                                .multilineTextAlignment(.center)
                                .lineLimit(2)
                                .accessibilityHidden(true)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(Spacing.screenMargin)
        }
    }

    private func artworkDescription(for card: Card) -> String? {
        guard let cardID = card.id, let deckID = viewModel.deck.id else { return nil }
        return (try? contentRepository.cardMeaning(cardID: cardID, deckID: deckID, locale: "en"))?.artworkDescription
    }
}

// MARK: - Convenience construction

extension EncyclopediaBrowseView {
    /// Builds the Learn tab's Encyclopedia surface from the default persistence stack,
    /// mirroring `HomeView.init?()`/`JournalTabView.init()`. Returns `nil` only if bundled
    /// content hasn't loaded — `ArcanoraApp` guarantees that happens before any tab shows.
    init?(onPaywallTriggered: ((String) -> Void)? = nil) {
        let context = PersistenceController.shared.container.viewContext
        let contentRepository = CoreDataContentRepository(context: context)
        guard let deck = try? contentRepository.defaultDeck() else { return nil }
        let favouriteRepository = CoreDataCardFavouriteRepository(context: context)

        self.init(
            viewModel: EncyclopediaViewModel(deck: deck, contentRepository: contentRepository),
            contentRepository: contentRepository,
            favouriteRepository: favouriteRepository,
            onPaywallTriggered: onPaywallTriggered
        )
    }
}
