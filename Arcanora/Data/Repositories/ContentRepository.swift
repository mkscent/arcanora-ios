//
//  ContentRepository.swift
//  Arcanora
//
//  Read access to versioned, backend-sourced catalog data (§16.1): decks, cards, authored
//  meanings, and spread definitions. File 02 (content pipeline) and file 03 (draw engine)
//  populate and consume this; it never touches CloudKit directly, matching every other
//  repository here.
//

import CoreData

protocol ContentRepository {
    func defaultDeck() throws -> Deck?
    func deck(id: UUID) throws -> Deck?
    func spreads() throws -> [Spread]
    func spread(slug: String) throws -> Spread?
    func card(id: UUID) throws -> Card?
    /// Content slug lookup (e.g. "the-magician") — how related-card references and
    /// per-card deep links resolve, since those never carry a local UUID (file 02/14).
    func card(slug: String) throws -> Card?
    /// Every card in the deck, sorted for stable display order — the Encyclopedia's
    /// browse surface (file 14) is this method's reason for existing.
    func cards(deckID: UUID) throws -> [Card]
    func cardMeaning(cardID: UUID, deckID: UUID, locale: String) throws -> CardMeaning?
}

final class CoreDataContentRepository: ContentRepository {
    private let context: NSManagedObjectContext

    init(context: NSManagedObjectContext) {
        self.context = context
    }

    func defaultDeck() throws -> Deck? {
        let request = Deck.fetchRequest()
        request.predicate = NSPredicate(format: "isDefault == YES")
        request.fetchLimit = 1
        return try context.fetch(request).first
    }

    func deck(id: UUID) throws -> Deck? {
        let request = Deck.fetchRequest()
        request.predicate = NSPredicate(format: "id == %@", id as CVarArg)
        request.fetchLimit = 1
        return try context.fetch(request).first
    }

    func spreads() throws -> [Spread] {
        let request = Spread.fetchRequest()
        request.sortDescriptors = [NSSortDescriptor(key: "sortOrder", ascending: true)]
        return try context.fetch(request)
    }

    func spread(slug: String) throws -> Spread? {
        let request = Spread.fetchRequest()
        request.predicate = NSPredicate(format: "slug == %@", slug)
        request.fetchLimit = 1
        return try context.fetch(request).first
    }

    func card(id: UUID) throws -> Card? {
        let request = Card.fetchRequest()
        request.predicate = NSPredicate(format: "id == %@", id as CVarArg)
        request.fetchLimit = 1
        return try context.fetch(request).first
    }

    func card(slug: String) throws -> Card? {
        let request = Card.fetchRequest()
        request.predicate = NSPredicate(format: "slug ==[cd] %@", slug)
        request.fetchLimit = 1
        return try context.fetch(request).first
    }

    func cards(deckID: UUID) throws -> [Card] {
        let request = Card.fetchRequest()
        request.predicate = NSPredicate(format: "deck.id == %@", deckID as CVarArg)
        request.sortDescriptors = [NSSortDescriptor(key: "sortOrder", ascending: true)]
        return try context.fetch(request)
    }

    func cardMeaning(cardID: UUID, deckID: UUID, locale: String) throws -> CardMeaning? {
        let request = CardMeaning.fetchRequest()
        request.predicate = NSPredicate(
            format: "card.id == %@ AND deck.id == %@ AND locale == %@",
            cardID as CVarArg, deckID as CVarArg, locale
        )
        request.fetchLimit = 1
        return try context.fetch(request).first
    }
}
