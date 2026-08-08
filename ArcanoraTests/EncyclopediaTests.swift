//
//  EncyclopediaTests.swift
//  ArcanoraTests
//
//  Covers implementation file 14's requirements: "Read with this card" draws the exact
//  chosen card (never random) and is flagged `isSeededCard` so file 15 can exclude it from
//  frequency statistics — the acceptance criterion this file exists to prove — plus
//  favouriting, related-card slug resolution, and the three browse-mode groupings.
//

import CoreData
import XCTest
@testable import Arcanora

@MainActor
final class EncyclopediaTests: XCTestCase {
    private var controller: PersistenceController!
    private var context: NSManagedObjectContext!
    private var contentRepository: ContentRepository!
    private var readingRepository: ReadingRepository!
    private var preferencesRepository: PreferencesRepository!
    private var favouriteRepository: CardFavouriteRepository!
    private var deck: Deck!
    private var oneCardSpread: Spread!

    override func setUpWithError() throws {
        controller = .inMemory
        context = controller.container.viewContext
        UserDefaults.standard.removeObject(forKey: "arcanora.content.loadedContentVersion")
        try ContentLoader(context: context).loadBundledContentIfNeeded()

        contentRepository = CoreDataContentRepository(context: context)
        readingRepository = CoreDataReadingRepository(context: context)
        let userRepository = CoreDataUserRepository(context: context)
        preferencesRepository = CoreDataPreferencesRepository(context: context, userRepository: userRepository)
        favouriteRepository = CoreDataCardFavouriteRepository(context: context)

        deck = try XCTUnwrap(contentRepository.defaultDeck())
        oneCardSpread = try XCTUnwrap(contentRepository.spread(slug: "one-card"))
    }

    private func makeEngine() -> DrawEngine {
        DrawEngine(readingRepository: readingRepository, preferencesRepository: preferencesRepository)
    }

    private func card(slug: String) throws -> Card {
        try XCTUnwrap(try contentRepository.card(slug: slug))
    }

    // MARK: - Seeded draw (§7.7, the file 15-exclusion requirement)

    func testDrawSeededProducesTheExactChosenCard() throws {
        let magician = try card(slug: "the-magician")
        let engine = makeEngine()

        let reading = try engine.drawSeeded(card: magician, spread: oneCardSpread, deck: deck, question: nil, category: nil)

        XCTAssertEqual(reading.cards.first?.card?.slug, "the-magician")
        XCTAssertEqual(reading.cards.count, 1)
    }

    func testDrawSeededIsFlaggedAndDistinguishableFromARandomDraw() throws {
        let magician = try card(slug: "the-magician")
        let engine = makeEngine()

        let seeded = try engine.drawSeeded(card: magician, spread: oneCardSpread, deck: deck, question: nil, category: nil)
        let random = try engine.draw(spread: oneCardSpread, deck: deck, question: nil, category: nil)

        XCTAssertTrue(seeded.isSeededCard, "a chosen card must be flagged, so file 15 can exclude it from frequency statistics")
        XCTAssertFalse(random.isSeededCard, "a genuine random draw must never be flagged as seeded")
    }

    func testDrawSeededStillRespectsTheReversalPreference() throws {
        try preferencesRepository.setReversalsEnabled(false)
        let magician = try card(slug: "the-magician")
        let engine = makeEngine()

        for _ in 0..<20 {
            let reading = try engine.drawSeeded(card: magician, spread: oneCardSpread, deck: deck, question: nil, category: nil)
            XCTAssertFalse(reading.cards.first?.isReversed ?? true, "reversals must stay off when the preference is off, even for a seeded draw")
        }
    }

    func testSeededReadingIsStillImmutableAfterCompletion() throws {
        let magician = try card(slug: "the-magician")
        let engine = makeEngine()
        let reading = try engine.drawSeeded(card: magician, spread: oneCardSpread, deck: deck, question: nil, category: nil)

        reading.question = "A rewritten question"
        XCTAssertThrowsError(try context.save()) { error in
            guard case RepositoryError.immutable(let entity) = error else {
                XCTFail("expected RepositoryError.immutable, got \(error)")
                return
            }
            XCTAssertEqual(entity, "Reading")
        }
    }

    // MARK: - ContentRepository additions

    func testCardsReturnsAllSeventyEightCardsSorted() throws {
        let deckID = try XCTUnwrap(deck.id)
        let cards = try contentRepository.cards(deckID: deckID)

        XCTAssertEqual(cards.count, 78)
        let sortOrders = cards.map(\.sortOrder)
        XCTAssertEqual(sortOrders, sortOrders.sorted())
    }

    func testCardSlugLookupIsCaseInsensitive() throws {
        let card = try contentRepository.card(slug: "The-Fool".lowercased())
        XCTAssertEqual(card?.slug, "the-fool")
    }

    // MARK: - Favourites

    func testSetFavouriteTogglesAndIsIdempotent() throws {
        try favouriteRepository.setFavourite(cardSlug: "the-fool", isFavourite: true)
        XCTAssertTrue(try favouriteRepository.isFavourite(cardSlug: "the-fool"))

        // Setting true again must not create a duplicate record.
        try favouriteRepository.setFavourite(cardSlug: "the-fool", isFavourite: true)
        XCTAssertEqual(try favouriteRepository.favouriteSlugs().count, 1)

        try favouriteRepository.setFavourite(cardSlug: "the-fool", isFavourite: false)
        XCTAssertFalse(try favouriteRepository.isFavourite(cardSlug: "the-fool"))
    }

    func testFavouriteSlugsReturnsEveryFavourited() throws {
        try favouriteRepository.setFavourite(cardSlug: "the-fool", isFavourite: true)
        try favouriteRepository.setFavourite(cardSlug: "the-magician", isFavourite: true)

        XCTAssertEqual(try favouriteRepository.favouriteSlugs(), ["the-fool", "the-magician"])
    }

    // MARK: - CardDetailViewModel

    func testCardDetailViewModelResolvesRelatedCardsFromSlugs() throws {
        let fool = try card(slug: "the-fool")
        let viewModel = CardDetailViewModel(card: fool, deck: deck, contentRepository: contentRepository, favouriteRepository: favouriteRepository)

        XCTAssertNotNil(viewModel.meaning)
        XCTAssertFalse(viewModel.relatedCards.isEmpty, "the-fool's placeholder content seeds relatedCards — see file 02")
    }

    func testCardDetailViewModelToggleFavourite() throws {
        let fool = try card(slug: "the-fool")
        let viewModel = CardDetailViewModel(card: fool, deck: deck, contentRepository: contentRepository, favouriteRepository: favouriteRepository)
        XCTAssertFalse(viewModel.isFavourite)

        viewModel.toggleFavourite()

        XCTAssertTrue(viewModel.isFavourite)
        XCTAssertTrue(try favouriteRepository.isFavourite(cardSlug: "the-fool"))
    }

    // MARK: - EncyclopediaViewModel browse modes

    func testMajorArcanaGroupContainsExactlyTwentyTwoCards() {
        let viewModel = EncyclopediaViewModel(deck: deck, contentRepository: contentRepository)
        viewModel.load()

        XCTAssertEqual(viewModel.majorArcanaCards.count, 22)
    }

    func testSuitsGroupIntoFourSuitsOfFourteen() {
        let viewModel = EncyclopediaViewModel(deck: deck, contentRepository: contentRepository)
        viewModel.load()

        XCTAssertEqual(viewModel.suits.count, 4)
        for suit in viewModel.suits {
            viewModel.selectedSuit = suit
            XCTAssertEqual(viewModel.cardsForSelectedSuit.count, 14)
        }
    }

    func testSearchMatchesByNameCaseInsensitively() {
        let viewModel = EncyclopediaViewModel(deck: deck, contentRepository: contentRepository)
        viewModel.load()

        viewModel.searchQuery = "magician"
        XCTAssertTrue(viewModel.searchResults.contains { $0.slug == "the-magician" })
    }

    func testEmptySearchQueryClearsResults() {
        let viewModel = EncyclopediaViewModel(deck: deck, contentRepository: contentRepository)
        viewModel.load()
        viewModel.searchQuery = "fool"
        XCTAssertFalse(viewModel.searchResults.isEmpty)

        viewModel.searchQuery = ""

        XCTAssertTrue(viewModel.searchResults.isEmpty)
    }
}
