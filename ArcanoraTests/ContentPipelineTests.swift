//
//  ContentPipelineTests.swift
//  ArcanoraTests
//
//  Covers implementation file 02's explicit acceptance criteria: a fresh install loads all
//  78 cards with zero network dependency, the integrity check passes against the
//  placeholder bundle, delta updates skip collections that haven't changed, and nothing in
//  the pipeline's output ever reads "Rider-Waite".
//

import CoreData
import XCTest
@testable import Arcanora

final class ContentPipelineTests: XCTestCase {

    // MARK: - Bundled load (zero network dependency)

    func testBundledContentLoadsAllCardsAndMeanings() throws {
        let controller = PersistenceController.inMemory
        let context = controller.container.viewContext
        resetLoadedContentVersion()

        let loader = ContentLoader(context: context)
        let didLoad = try loader.loadBundledContentIfNeeded()
        XCTAssertTrue(didLoad)

        let cards = try context.fetch(Card.fetchRequest())
        XCTAssertEqual(cards.count, 78)

        let meanings = try context.fetch(CardMeaning.fetchRequest())
        XCTAssertEqual(meanings.count, 78)

        let spreads = try context.fetch(Spread.fetchRequest())
        XCTAssertEqual(spreads.count, 7)

        let decks = try context.fetch(Deck.fetchRequest())
        XCTAssertEqual(decks.count, 1)
        XCTAssertEqual(decks.first?.isDefault, true)

        XCTAssertNotNil(ReflectionPromptStore.load())
        XCTAssertEqual(ReflectionPromptStore.load()?.prompts.count, 200)
    }

    func testBundledLoadIsIdempotent() throws {
        let controller = PersistenceController.inMemory
        let context = controller.container.viewContext
        resetLoadedContentVersion()

        let loader = ContentLoader(context: context)
        XCTAssertTrue(try loader.loadBundledContentIfNeeded())
        XCTAssertFalse(try loader.loadBundledContentIfNeeded(), "re-running against the same version must be a no-op")

        let cards = try context.fetch(Card.fetchRequest())
        XCTAssertEqual(cards.count, 78, "re-running must upsert, never duplicate")
    }

    // MARK: - Content integrity (§12.1, §6.11)

    func testIntegrityCheckPassesAgainstPlaceholderBundle() throws {
        let controller = PersistenceController.inMemory
        let context = controller.container.viewContext
        resetLoadedContentVersion()
        try ContentLoader(context: context).loadBundledContentIfNeeded()

        let issues = try ContentIntegrityChecker.check(context: context)
        XCTAssertEqual(issues, [], "placeholder bundle must have zero missing fields even before real copy exists")
    }

    func testIntegrityCheckCatchesMissingArtworkDescription() throws {
        let controller = PersistenceController.inMemory
        let context = controller.container.viewContext
        resetLoadedContentVersion()
        try ContentLoader(context: context).loadBundledContentIfNeeded()

        let meaning = try XCTUnwrap(context.fetch(CardMeaning.fetchRequest()).first)
        meaning.artworkDescription = ""
        try context.save()

        let issues = try ContentIntegrityChecker.check(context: context)
        XCTAssertTrue(issues.contains { $0.reason.contains("artworkDescription") })
    }

    // MARK: - Trademark guard (§12.2)

    func testNoBundledContentMentionsRiderWaite() throws {
        let bundleRoot = try XCTUnwrap(Bundle.main.url(forResource: "Bundled/v0/manifest", withExtension: "json"))
            .deletingLastPathComponent().deletingLastPathComponent()

        let enumerator = try XCTUnwrap(FileManager.default.enumerator(at: bundleRoot, includingPropertiesForKeys: nil))
        var checked = 0
        for case let url as URL in enumerator where url.pathExtension == "json" {
            let contents = try String(contentsOf: url, encoding: .utf8)
            XCTAssertFalse(
                contents.lowercased().contains("rider-waite"),
                "\(url.lastPathComponent) must never mention \"Rider-Waite\" (§12.2)"
            )
            checked += 1
        }
        XCTAssertGreaterThan(checked, 80, "sanity check that the enumerator actually walked the bundle")
    }

    func testIntegrityCheckCatchesRiderWaiteDeckName() throws {
        let controller = PersistenceController.inMemory
        let context = controller.container.viewContext
        resetLoadedContentVersion()
        try ContentLoader(context: context).loadBundledContentIfNeeded()

        let deck = try XCTUnwrap(context.fetch(Deck.fetchRequest()).first)
        deck.name = "Rider-Waite Tarot"
        try context.save()

        let issues = try ContentIntegrityChecker.check(context: context)
        XCTAssertTrue(issues.contains { $0.reason.contains("Rider-Waite") })
    }

    // MARK: - Delta update (only changed collections download)

    func testDeltaUpdateRefetchesOnlyTheChangedCollection() async throws {
        let controller = PersistenceController.inMemory
        let context = controller.container.viewContext
        resetLoadedContentVersion()
        let loader = ContentLoader(context: context)
        try loader.loadBundledContentIfNeeded()

        // The live Content API has no per-record fetch — bumping one meaning bumps the whole
        // cardMeanings collection version, so the client re-downloads all 78 meanings, but
        // spreads/reflection-prompts (unchanged collections) must still cost zero requests.
        let fixture = FixtureContentAPIClient(baseManifestBundle: Bundle.main)
        fixture.bumpCardMeaning(cardSlug: "the-fool", newUprightMeaning: "Updated upright meaning for The Fool.")

        let updateService = ContentUpdateService(apiClient: fixture, loader: loader)
        let summary = try await updateService.checkForUpdates()

        XCTAssertEqual(summary.recordsUpdated, 78, "the whole cardMeanings collection re-applies, not just the one edited record")
        XCTAssertEqual(fixture.fetchCardMeaningsCallCount, 1)
        XCTAssertEqual(fixture.fetchSpreadsCallCount, 0, "spreads didn't change, so they must not be re-fetched")
        XCTAssertEqual(fixture.fetchReflectionPromptsCallCount, 0, "reflection prompts didn't change, so they must not be re-fetched")
        XCTAssertGreaterThan(summary.bytesDownloaded, 0)

        let request = CardMeaning.fetchRequest()
        request.predicate = NSPredicate(format: "card.slug == %@", "the-fool")
        request.fetchLimit = 1
        let meaning = try XCTUnwrap(context.fetch(request).first)
        XCTAssertEqual(meaning.uprightMeaning, "Updated upright meaning for The Fool.")
    }

    func testDeltaUpdateWithNoChangesDownloadsNothing() async throws {
        let controller = PersistenceController.inMemory
        let context = controller.container.viewContext
        resetLoadedContentVersion()
        let loader = ContentLoader(context: context)
        try loader.loadBundledContentIfNeeded()

        let fixture = FixtureContentAPIClient(baseManifestBundle: Bundle.main)
        let updateService = ContentUpdateService(apiClient: fixture, loader: loader)
        let summary = try await updateService.checkForUpdates()

        XCTAssertEqual(summary.recordsUpdated, 0)
        XCTAssertEqual(fixture.fetchCardMeaningsCallCount, 0)
        XCTAssertEqual(fixture.fetchSpreadsCallCount, 0)
        XCTAssertEqual(fixture.fetchReflectionPromptsCallCount, 0)
        XCTAssertEqual(summary.bytesDownloaded, 0)
    }

    // MARK: - Helpers

    private func resetLoadedContentVersion() {
        UserDefaults.standard.removeObject(forKey: "arcanora.content.loadedContentVersion")
        UserDefaults.standard.removeObject(forKey: "arcanora.content.recordVersions")
        UserDefaults.standard.removeObject(forKey: "arcanora.content.collectionVersions")
        UserDefaults.standard.removeObject(forKey: "arcanora.content.reflectionPrompts")
    }
}

/// A fixture `ContentAPIClient` backed by the same bundled JSON the app ships, so tests
/// exercise real payload decoding without needing file 09's backend to be reachable. Mirrors
/// the live API's collection-level `since=` behavior: a fetch call for an unchanged collection
/// version returns an empty collection, and any change returns the whole collection.
private final class FixtureContentAPIClient: ContentAPIClient {
    private(set) var fetchCardMeaningsCallCount = 0
    private(set) var fetchSpreadsCallCount = 0
    private(set) var fetchReflectionPromptsCallCount = 0

    private var manifest: ContentManifest
    private var cardMeanings: [CardMeaningPayload]
    private let spreads: [SpreadPayload]
    private let reflectionPrompts: ReflectionPromptsPayload

    init(baseManifestBundle: Bundle) {
        func bundled<T: Decodable>(_ resource: String, as type: T.Type) -> T {
            let url = baseManifestBundle.url(forResource: "Bundled/v0/\(resource)", withExtension: "json")!
            return try! JSONDecoder().decode(T.self, from: try! Data(contentsOf: url))
        }

        self.manifest = bundled("manifest", as: ContentManifest.self)
        self.spreads = bundled("spreads", as: [SpreadPayload].self)
        self.reflectionPrompts = bundled("reflection-prompts/en", as: ReflectionPromptsPayload.self)
        self.cardMeanings = manifest.records
            .filter { $0.type == .cardMeaning }
            .map { bundled(String($0.path.dropLast(5)), as: CardMeaningPayload.self) }
    }

    /// Simulates a backend content edit: bumps the whole cardMeanings collection version,
    /// since the live API has no per-record versioning.
    func bumpCardMeaning(cardSlug: String, newUprightMeaning: String) {
        guard let index = cardMeanings.firstIndex(where: { $0.cardID == cardSlug }) else {
            fatalError("no card meaning for \(cardSlug)")
        }
        let original = cardMeanings[index]
        cardMeanings[index] = CardMeaningPayload(
            cardID: original.cardID, deckID: original.deckID, locale: original.locale,
            keywords: original.keywords, uprightMeaning: newUprightMeaning,
            reversedMeaning: original.reversedMeaning, love: original.love, career: original.career,
            money: original.money, personalGrowth: original.personalGrowth, spirituality: original.spirituality,
            symbolism: original.symbolism, longDescription: original.longDescription,
            artworkDescription: original.artworkDescription, element: original.element,
            astrologicalAssociation: original.astrologicalAssociation, numerology: original.numerology,
            relatedCards: original.relatedCards
        )
        manifest = ContentManifest(
            contentVersion: manifest.contentVersion, locale: manifest.locale, deckSlug: manifest.deckSlug,
            cardContentVersion: "1.0.1", spreadsVersion: manifest.spreadsVersion,
            reflectionPromptsVersion: manifest.reflectionPromptsVersion,
            crisisResourcesVersion: manifest.crisisResourcesVersion, records: manifest.records
        )
    }

    func fetchManifest(locale: String) async throws -> ContentManifest {
        manifest
    }

    func fetchCardMeanings(locale: String, since: String?) async throws -> CardMeaningsPage {
        fetchCardMeaningsCallCount += 1
        let unchanged = since != nil && since == manifest.cardContentVersion
        return CardMeaningsPage(cardContentVersion: manifest.cardContentVersion, cards: unchanged ? [] : cardMeanings)
    }

    func fetchSpreads(since: String?) async throws -> SpreadsPage {
        fetchSpreadsCallCount += 1
        let unchanged = since != nil && since == manifest.spreadsVersion
        return SpreadsPage(spreadsVersion: manifest.spreadsVersion, spreads: unchanged ? [] : spreads)
    }

    func fetchReflectionPrompts(locale: String, since: String?) async throws -> ReflectionPromptsPage {
        fetchReflectionPromptsCallCount += 1
        let unchanged = since != nil && since == manifest.reflectionPromptsVersion
        return ReflectionPromptsPage(
            reflectionPromptsVersion: manifest.reflectionPromptsVersion,
            locale: reflectionPrompts.locale,
            prompts: unchanged ? [] : reflectionPrompts.prompts
        )
    }
}
