//
//  ContentPipelineTests.swift
//  ArcanoraTests
//
//  Covers implementation file 02's explicit acceptance criteria: a fresh install loads all
//  78 cards with zero network dependency, the integrity check passes against the
//  placeholder bundle, delta updates fetch only changed records, and nothing in the
//  pipeline's output ever reads "Rider-Waite".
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

    // MARK: - Delta update (only changed records download)

    func testDeltaUpdateOnlyDownloadsChangedRecords() async throws {
        let controller = PersistenceController.inMemory
        let context = controller.container.viewContext
        resetLoadedContentVersion()
        let loader = ContentLoader(context: context)
        try loader.loadBundledContentIfNeeded()

        // Everything is already at v1.0.0 except one meaning, which the fixture manifest
        // bumps to v1.0.1 with new text — this is the only record that should download.
        let fixture = FixtureContentAPIClient(baseManifestBundle: Bundle.main)
        fixture.bumpCardMeaning(cardSlug: "the-fool", newUprightMeaning: "Updated upright meaning for The Fool.")

        let updateService = ContentUpdateService(apiClient: fixture, loader: loader)
        let summary = try await updateService.checkForUpdates()

        XCTAssertEqual(summary.recordsUpdated, 1, "only the one changed record should be fetched, not the full 78-card set")
        XCTAssertEqual(fixture.fetchRecordDataCallCount, 1)
        XCTAssertGreaterThan(summary.bytesDownloaded, 0)
        XCTAssertLessThan(summary.bytesDownloaded, 5_000, "one meaning record, not the whole bundle")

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
        XCTAssertEqual(fixture.fetchRecordDataCallCount, 0)
        XCTAssertEqual(summary.bytesDownloaded, 0)
    }

    // MARK: - Helpers

    private func resetLoadedContentVersion() {
        UserDefaults.standard.removeObject(forKey: "arcanora.content.loadedContentVersion")
        UserDefaults.standard.removeObject(forKey: "arcanora.content.recordVersions")
        UserDefaults.standard.removeObject(forKey: "arcanora.content.reflectionPrompts")
    }
}

/// A fixture `ContentAPIClient` backed by the same bundled JSON the app ships, so tests
/// exercise real payload decoding without needing file 09's backend to exist yet.
private final class FixtureContentAPIClient: ContentAPIClient {
    private(set) var fetchRecordDataCallCount = 0

    private let bundle: Bundle
    private var manifest: ContentManifest
    private var overridePaths: [String: Data] = [:]

    init(baseManifestBundle: Bundle) {
        self.bundle = baseManifestBundle
        let url = baseManifestBundle.url(forResource: "Bundled/v0/manifest", withExtension: "json")!
        self.manifest = try! JSONDecoder().decode(ContentManifest.self, from: try! Data(contentsOf: url))
    }

    func bumpCardMeaning(cardSlug: String, newUprightMeaning: String) {
        let recordID = "meaning-classic-en-\(cardSlug)"
        guard let index = manifest.records.firstIndex(where: { $0.id == recordID }) else {
            fatalError("no manifest record for \(recordID)")
        }
        let original = manifest.records[index]
        let bumped = ContentManifestRecord(id: original.id, type: original.type, version: "1.0.1", path: original.path)
        manifest = ContentManifest(
            contentVersion: manifest.contentVersion,
            locale: manifest.locale,
            deckSlug: manifest.deckSlug,
            records: manifest.records.enumerated().map { $0.offset == index ? bumped : $0.element }
        )

        let data = try! Data(contentsOf: bundle.url(forResource: "Bundled/v0/\(original.path.dropLast(5))", withExtension: "json")!)
        var payload = try! JSONDecoder().decode(CardMeaningPayload.self, from: data)
        payload = CardMeaningPayload(
            cardID: payload.cardID, deckID: payload.deckID, locale: payload.locale,
            keywords: payload.keywords, uprightMeaning: newUprightMeaning,
            reversedMeaning: payload.reversedMeaning, love: payload.love, career: payload.career,
            money: payload.money, personalGrowth: payload.personalGrowth, spirituality: payload.spirituality,
            symbolism: payload.symbolism, longDescription: payload.longDescription,
            artworkDescription: payload.artworkDescription, element: payload.element,
            astrologicalAssociation: payload.astrologicalAssociation, numerology: payload.numerology,
            relatedCards: payload.relatedCards
        )
        overridePaths[original.path] = try! JSONEncoder().encode(payload)
    }

    func fetchManifest() async throws -> ContentManifest {
        manifest
    }

    func fetchRecordData(at path: String) async throws -> Data {
        fetchRecordDataCallCount += 1
        if let override = overridePaths[path] {
            return override
        }
        let resource = "Bundled/v0/\(path.dropLast(5))"
        let url = bundle.url(forResource: resource, withExtension: "json")!
        return try Data(contentsOf: url)
    }
}
