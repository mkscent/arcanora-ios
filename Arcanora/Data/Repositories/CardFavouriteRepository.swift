//
//  CardFavouriteRepository.swift
//  Arcanora
//
//  §7.7's Favourite action. Deliberately its own small repository, not folded into
//  `ContentRepository`: `Card`/`CardMeaning` are shared, seeded content (identical across
//  installs, rewritten by file 02's content pipeline), while a favourite is genuine
//  per-user data that must sync via the private CloudKit database like everything else in
//  `Arcanora/Data/Repositories`. Keyed by the content bundle's stable slug (not a local
//  `Card` UUID) — the same precedent `CardMeaning.relatedCardSlugs` already set — so a
//  favourite survives a content reseed.
//

import CoreData

protocol CardFavouriteRepository {
    func isFavourite(cardSlug: String) throws -> Bool
    func setFavourite(cardSlug: String, isFavourite: Bool) throws
    func favouriteSlugs() throws -> Set<String>
}

final class CoreDataCardFavouriteRepository: CardFavouriteRepository {
    private let context: NSManagedObjectContext

    init(context: NSManagedObjectContext) {
        self.context = context
    }

    func isFavourite(cardSlug: String) throws -> Bool {
        try context.count(for: Self.request(for: cardSlug)) > 0
    }

    func setFavourite(cardSlug: String, isFavourite: Bool) throws {
        let existing = try context.fetch(Self.request(for: cardSlug)).first

        if isFavourite {
            guard existing == nil else { return }
            let favourite = CardFavourite(context: context)
            favourite.id = UUID()
            favourite.cardSlug = cardSlug
            favourite.createdAt = Date()
            try context.save()
        } else {
            guard let existing else { return }
            context.delete(existing)
            try context.save()
        }
    }

    func favouriteSlugs() throws -> Set<String> {
        Set(try context.fetch(CardFavourite.fetchRequest()).compactMap(\.cardSlug))
    }

    private static func request(for cardSlug: String) -> NSFetchRequest<CardFavourite> {
        let request = CardFavourite.fetchRequest()
        request.predicate = NSPredicate(format: "cardSlug ==[cd] %@", cardSlug)
        request.fetchLimit = 1
        return request
    }
}
