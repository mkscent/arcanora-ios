//
//  DataDeletionViewModelTests.swift
//  ArcanoraTests
//
//  File 18 steps 10–11: export-before-delete and the two deletion actions this view model
//  exposes — "delete all journal content" (journal only) and "delete everything" (the
//  whole account), including the app-wide reset signal used to route back to onboarding.
//

import CoreData
import XCTest
@testable import Arcanora

@MainActor
final class DataDeletionViewModelTests: XCTestCase {
    private var controller: PersistenceController!
    private var context: NSManagedObjectContext!
    private var contentRepository: ContentRepository!
    private var readingRepository: ReadingRepository!
    private var journalRepository: JournalRepository!
    private var userRepository: UserRepository!
    private var viewModel: DataDeletionViewModel!
    private var deck: Deck!
    private var oneCardSpread: Spread!

    override func setUpWithError() throws {
        controller = .inMemory
        context = controller.container.viewContext
        UserDefaults.standard.removeObject(forKey: "arcanora.content.loadedContentVersion")
        try ContentLoader(context: context).loadBundledContentIfNeeded()

        contentRepository = CoreDataContentRepository(context: context)
        readingRepository = CoreDataReadingRepository(context: context)
        journalRepository = CoreDataJournalRepository(context: context)
        userRepository = CoreDataUserRepository(context: context)
        deck = try XCTUnwrap(contentRepository.defaultDeck())
        oneCardSpread = try XCTUnwrap(contentRepository.spread(slug: "one-card"))

        let journalDeletionService = JournalDeletionService(journalRepository: journalRepository)
        let fullAccountDeletionService = CoreDataFullAccountDeletionService(
            context: context,
            journalDeletionService: journalDeletionService,
            userRepository: userRepository
        )
        viewModel = DataDeletionViewModel(
            journalRepository: journalRepository,
            journalDeletionService: journalDeletionService,
            exportService: OnDeviceJournalExportService(),
            fullAccountDeletionService: fullAccountDeletionService
        )
    }

    private func makeReadingWithJournalEntry() throws -> Reading {
        let cardRequest = Card.fetchRequest()
        cardRequest.predicate = NSPredicate(format: "slug == %@", "the-fool")
        cardRequest.fetchLimit = 1
        let card = try XCTUnwrap(context.fetch(cardRequest).first)

        let reading = try readingRepository.createReading(
            spread: oneCardSpread, deck: deck, question: "A question", category: nil,
            isDailyCard: false, readingLocalDate: nil, reversalsEnabled: true,
            drawnCards: [DrawnCard(card: card, positionIndex: 0, positionLabel: "Your question", isReversed: false)]
        )
        _ = try journalRepository.createEntry(reading: reading, note: "A note worth exporting", mood: nil, tags: [])
        return reading
    }

    func testExportedJournalPDFURLIsNilWithNoEntries() {
        XCTAssertNil(viewModel.exportedJournalPDFURL())
    }

    func testExportedJournalPDFURLProducesAReadableFileWhenEntriesExist() throws {
        _ = try makeReadingWithJournalEntry()

        let url = try XCTUnwrap(viewModel.exportedJournalPDFURL())
        let data = try Data(contentsOf: url)
        XCTAssertFalse(data.isEmpty)
    }

    func testDeleteAllJournalContentRemovesEntriesButNotReadings() throws {
        let reading = try makeReadingWithJournalEntry()

        viewModel.deleteAllJournalContent()

        XCTAssertTrue(try journalRepository.entries(includeArchived: true, includeDeleted: true).isEmpty)
        XCTAssertNotNil(try readingRepository.reading(id: XCTUnwrap(reading.id)))
    }

    func testDeleteEverythingSetsDidDeleteEverythingAndWipesData() throws {
        _ = try makeReadingWithJournalEntry()
        XCTAssertFalse(viewModel.didDeleteEverything)

        viewModel.deleteEverything()

        XCTAssertTrue(viewModel.didDeleteEverything)
        XCTAssertTrue(try readingRepository.readingsForAnalysis().isEmpty)
        XCTAssertTrue(try journalRepository.entries(includeArchived: true, includeDeleted: true).isEmpty)
    }
}
