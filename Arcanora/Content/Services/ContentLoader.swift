//
//  ContentLoader.swift
//  Arcanora
//
//  Loads the bundled content JSON into the Card/CardMeaning/Deck/Spread entities. Runs at
//  first launch with zero network dependency, and again whenever an app update ships a
//  newer bundled `contentVersion` than what's already loaded — idempotent either way,
//  since every write here is an upsert keyed by stable slug, never a blind insert.
//
//  `apply(record:data:)` is also the method `ContentUpdateService` calls for a single
//  delta-fetched record, so a bundled load and a server delta go through the exact same
//  upsert logic and can never disagree about what a record means.
//

import CoreData
import Foundation

final class ContentLoader {
    enum LoaderError: Error, Equatable {
        case missingBundleResource(String)
        case unresolvedDeck(String)
        case unresolvedCard(String)
    }

    private enum DefaultsKeys {
        static let loadedContentVersion = "arcanora.content.loadedContentVersion"
    }

    private let context: NSManagedObjectContext
    private let bundle: Bundle
    private let bundleContentRoot: String

    init(context: NSManagedObjectContext, bundle: Bundle = .main, bundleContentRoot: String = "Bundled/v0") {
        self.context = context
        self.bundle = bundle
        self.bundleContentRoot = bundleContentRoot
    }

    // MARK: - Bundled load

    /// Returns `true` if content was (re)loaded, `false` if the bundle's version was
    /// already applied and nothing needed to happen.
    @discardableResult
    func loadBundledContentIfNeeded() throws -> Bool {
        let manifest = try loadBundledManifest()
        guard UserDefaults.standard.string(forKey: DefaultsKeys.loadedContentVersion) != manifest.contentVersion else {
            return false
        }

        for record in manifest.records {
            try apply(record: record, data: try loadBundledData(at: record.path))
        }
        try save()

        UserDefaults.standard.set(manifest.contentVersion, forKey: DefaultsKeys.loadedContentVersion)
        ContentRecordVersionStore.merge(Dictionary(uniqueKeysWithValues: manifest.records.map { ($0.id, $0.version) }))
        // Seeds ContentUpdateService's collection-level bookkeeping too, so a `checkForUpdates()`
        // right after a bundled load correctly no-ops against an unchanged live manifest instead
        // of treating every collection as never-yet-applied.
        ContentCollectionVersionStore.merge([
            .cardMeanings: manifest.cardContentVersion,
            .spreads: manifest.spreadsVersion,
            .reflectionPrompts: manifest.reflectionPromptsVersion,
        ])
        return true
    }

    func loadBundledManifest() throws -> ContentManifest {
        try JSONDecoder().decode(ContentManifest.self, from: loadBundledData(at: "manifest.json"))
    }

    private func loadBundledData(at relativePath: String) throws -> Data {
        let resource = "\(bundleContentRoot)/\(relativePath)"
        guard let url = bundle.url(forResource: resource, withExtension: nil) else {
            throw LoaderError.missingBundleResource(resource)
        }
        return try Data(contentsOf: url)
    }

    /// `apply(record:data:)` intentionally does not save — callers applying many records
    /// (a bulk load, or `ContentUpdateService` processing a batch of deltas) call this once
    /// at the end rather than once per record.
    func save() throws {
        guard context.hasChanges else { return }
        try context.save()
    }

    // MARK: - Record application (shared with ContentUpdateService)

    func apply(record: ContentManifestRecord, data: Data) throws {
        let decoder = JSONDecoder()
        switch record.type {
        case .deck:
            try upsertDeck(decoder.decode(DeckPayload.self, from: data))
        case .cards:
            for card in try decoder.decode([CardPayload].self, from: data) {
                try upsertCard(card)
            }
        case .spreads:
            for spread in try decoder.decode([SpreadPayload].self, from: data) {
                try upsertSpread(spread)
            }
        case .cardMeaning:
            try upsertMeaning(decoder.decode(CardMeaningPayload.self, from: data))
        case .reflectionPrompts:
            try upsertReflectionPrompts(decoder.decode(ReflectionPromptsPayload.self, from: data))
        }
    }

    // MARK: - Collection-level application (ContentUpdateService, live Content API)

    /// The live Content API serves card meanings as one bulk collection, not one manifest
    /// record per card — this is `apply(record:data:)`'s `.cardMeaning` case, applied in bulk,
    /// so a network delta and the bundled per-card load can never disagree about what a record
    /// means.
    func applyCardMeanings(_ payloads: [CardMeaningPayload]) throws {
        for payload in payloads {
            try upsertMeaning(payload)
        }
    }

    func applySpreads(_ payloads: [SpreadPayload]) throws {
        for payload in payloads {
            try upsertSpread(payload)
        }
    }

    func applyReflectionPrompts(_ payload: ReflectionPromptsPayload) throws {
        try upsertReflectionPrompts(payload)
    }

    // MARK: - Upserts

    @discardableResult
    private func upsertDeck(_ payload: DeckPayload) throws -> Deck {
        let deck = try findDeck(slug: payload.id) ?? {
            let created = Deck(context: context)
            created.id = UUID()
            created.slug = payload.id
            created.createdAt = Date()
            return created
        }()
        deck.name = payload.name
        deck.isDefault = payload.isDefault
        deck.cardBackAssetName = payload.cardBackAssetName
        deck.releaseVersion = payload.releaseVersion
        deck.modifiedAt = Date()
        return deck
    }

    @discardableResult
    private func upsertCard(_ payload: CardPayload) throws -> Card {
        guard let deck = try findDeck(slug: payload.deckID) else {
            throw LoaderError.unresolvedDeck(payload.deckID)
        }
        let card = try findCard(slug: payload.slug) ?? {
            let created = Card(context: context)
            created.id = UUID()
            created.slug = payload.slug
            created.createdAt = Date()
            return created
        }()
        card.name = payload.name
        card.arcana = payload.arcana
        card.suit = payload.suit
        card.number = Int32(payload.number)
        card.sortOrder = Int32(payload.sortOrder)
        card.imageAssetName = payload.imageAssetName
        card.deck = deck
        card.modifiedAt = Date()
        return card
    }

    @discardableResult
    private func upsertSpread(_ payload: SpreadPayload) throws -> Spread {
        let request = Spread.fetchRequest()
        request.predicate = NSPredicate(format: "slug == %@", payload.id)
        request.fetchLimit = 1
        let spread = try context.fetch(request).first ?? {
            let created = Spread(context: context)
            created.id = UUID()
            created.slug = payload.id
            created.createdAt = Date()
            return created
        }()
        spread.name = payload.name
        spread.cardCount = Int32(payload.cardCount)
        spread.sortOrder = Int32(payload.sortOrder)
        spread.modifiedAt = Date()

        let existingByIndex = Dictionary(
            uniqueKeysWithValues: ((spread.positions as? Set<SpreadPosition>) ?? []).map { (Int($0.index), $0) }
        )
        for positionPayload in payload.positions {
            let position = existingByIndex[positionPayload.index] ?? {
                let created = SpreadPosition(context: context)
                created.id = UUID()
                created.createdAt = Date()
                created.spread = spread
                return created
            }()
            position.index = Int32(positionPayload.index)
            position.label = positionPayload.label
            position.modifiedAt = Date()
        }
        return spread
    }

    @discardableResult
    private func upsertMeaning(_ payload: CardMeaningPayload) throws -> CardMeaning {
        guard let deck = try findDeck(slug: payload.deckID) else {
            throw LoaderError.unresolvedDeck(payload.deckID)
        }
        guard let card = try findCard(slug: payload.cardID) else {
            throw LoaderError.unresolvedCard(payload.cardID)
        }

        let request = CardMeaning.fetchRequest()
        request.predicate = NSPredicate(
            format: "card.slug == %@ AND deck.slug == %@ AND locale == %@",
            payload.cardID, payload.deckID, payload.locale
        )
        request.fetchLimit = 1
        let meaning = try context.fetch(request).first ?? {
            let created = CardMeaning(context: context)
            created.id = UUID()
            created.createdAt = Date()
            return created
        }()

        meaning.card = card
        meaning.deck = deck
        meaning.locale = payload.locale
        meaning.keywords = payload.keywords
        meaning.uprightMeaning = payload.uprightMeaning
        meaning.reversedMeaning = payload.reversedMeaning
        meaning.love = payload.love
        meaning.career = payload.career
        meaning.money = payload.money
        meaning.personalGrowth = payload.personalGrowth
        meaning.spirituality = payload.spirituality
        meaning.symbolism = payload.symbolism
        meaning.longDescription = payload.longDescription
        meaning.artworkDescription = payload.artworkDescription
        meaning.element = payload.element
        meaning.astrologicalAssociation = payload.astrologicalAssociation
        meaning.numerology = payload.numerology
        meaning.relatedCardSlugs = payload.relatedCards
        meaning.modifiedAt = Date()
        return meaning
    }

    private func upsertReflectionPrompts(_ payload: ReflectionPromptsPayload) throws {
        ReflectionPromptStore.save(payload)
    }

    // MARK: - Lookups

    private func findDeck(slug: String) throws -> Deck? {
        let request = Deck.fetchRequest()
        request.predicate = NSPredicate(format: "slug == %@", slug)
        request.fetchLimit = 1
        return try context.fetch(request).first
    }

    private func findCard(slug: String) throws -> Card? {
        let request = Card.fetchRequest()
        request.predicate = NSPredicate(format: "slug == %@", slug)
        request.fetchLimit = 1
        return try context.fetch(request).first
    }
}
