//
//  CardDetailViewModel.swift
//  Arcanora
//
//  §7.7 step 2. `relatedCards` resolves `CardMeaning.relatedCardSlugs` (stable content
//  slugs, per file 02) to actual `Card`s at read time — never a local UUID reference.
//

import Combine
import Foundation

@MainActor
final class CardDetailViewModel: ObservableObject {
    @Published private(set) var meaning: CardMeaning?
    @Published private(set) var isFavourite: Bool = false
    @Published private(set) var relatedCards: [Card] = []

    let card: Card
    let deck: Deck
    private let contentRepository: ContentRepository
    private let favouriteRepository: CardFavouriteRepository

    init(card: Card, deck: Deck, contentRepository: ContentRepository, favouriteRepository: CardFavouriteRepository) {
        self.card = card
        self.deck = deck
        self.contentRepository = contentRepository
        self.favouriteRepository = favouriteRepository
        load()
    }

    func load() {
        if let cardID = card.id, let deckID = deck.id {
            meaning = try? contentRepository.cardMeaning(cardID: cardID, deckID: deckID, locale: "en")
        }
        isFavourite = (try? favouriteRepository.isFavourite(cardSlug: card.slug ?? "")) ?? false
        relatedCards = (meaning?.relatedCardSlugs ?? []).compactMap { try? contentRepository.card(slug: $0) }
    }

    func toggleFavourite() {
        guard let slug = card.slug else { return }
        let newValue = !isFavourite
        try? favouriteRepository.setFavourite(cardSlug: slug, isFavourite: newValue)
        isFavourite = newValue
    }
}
