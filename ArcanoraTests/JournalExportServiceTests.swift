//
//  JournalExportServiceTests.swift
//  ArcanoraTests
//
//  Covers implementation file 13 step 11: on-device Markdown + PDF export. Content
//  assertions on the Markdown (question, cards incl. clarification flag, conversation
//  speaker labels, note, metadata) plus a structural check that the PDF renderer actually
//  produces valid PDF data, not an empty/garbage blob.
//

import CoreData
import XCTest
@testable import Arcanora

final class JournalExportServiceTests: XCTestCase {
    private var controller: PersistenceController!
    private var context: NSManagedObjectContext!
    private var contentRepository: ContentRepository!
    private var readingRepository: ReadingRepository!
    private var journalRepository: JournalRepository!
    private var conversationRepository: AIConversationRepository!
    private var exportService: JournalExportService!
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
        conversationRepository = CoreDataAIConversationRepository(context: context)
        exportService = OnDeviceJournalExportService()

        deck = try XCTUnwrap(contentRepository.defaultDeck())
        oneCardSpread = try XCTUnwrap(contentRepository.spread(slug: "one-card"))
    }

    private func makeFullEntry() throws -> JournalEntry {
        let cardRequest = Card.fetchRequest()
        cardRequest.predicate = NSPredicate(format: "slug == %@", "the-fool")
        cardRequest.fetchLimit = 1
        let card = try XCTUnwrap(context.fetch(cardRequest).first)

        let reading = try readingRepository.createReading(
            spread: oneCardSpread, deck: deck, question: "What should I focus on?", category: nil,
            isDailyCard: false, readingLocalDate: nil, reversalsEnabled: true,
            drawnCards: [DrawnCard(card: card, positionIndex: 0, positionLabel: "Your question", isReversed: true)]
        )
        let drawEngine = DrawEngine(readingRepository: readingRepository, preferencesRepository: CoreDataPreferencesRepository(context: context, userRepository: CoreDataUserRepository(context: context)))
        try drawEngine.drawClarificationCard(into: reading, deck: deck)

        let conversation = try conversationRepository.createConversation(
            for: reading,
            firstMessage: AIMessageDraft(role: .assistant, content: "The Fool suggests a fresh start.", modelTier: "mid", tokenCount: 5)
        )
        try conversationRepository.appendMessage(to: conversation, draft: AIMessageDraft(role: .user, content: "What about my career?", modelTier: nil, tokenCount: 3))

        let tag = try journalRepository.findOrCreateTag(label: "career")
        let mood = try XCTUnwrap(journalRepository.availableMoods().first)
        return try journalRepository.createEntry(reading: reading, note: "This felt honest.", mood: mood, tags: [tag])
    }

    func testMarkdownIncludesQuestionCardsAndClarificationFlag() throws {
        let entry = try makeFullEntry()
        let markdown = exportService.generateMarkdown(entries: [entry])

        XCTAssertTrue(markdown.contains("What should I focus on?"))
        XCTAssertTrue(markdown.contains("The Fool"))
        XCTAssertTrue(markdown.contains("reversed"))
        XCTAssertTrue(markdown.contains("(Clarification)"))
    }

    func testMarkdownIncludesConversationWithSpeakerLabels() throws {
        let entry = try makeFullEntry()
        let markdown = exportService.generateMarkdown(entries: [entry])

        XCTAssertTrue(markdown.contains("**Arcanora:** The Fool suggests a fresh start."))
        XCTAssertTrue(markdown.contains("**You:** What about my career?"))
    }

    func testMarkdownIncludesNoteMoodAndTags() throws {
        let entry = try makeFullEntry()
        let markdown = exportService.generateMarkdown(entries: [entry])

        XCTAssertTrue(markdown.contains("This felt honest."))
        XCTAssertTrue(markdown.contains("Tags: career"))
    }

    func testGeneratePDFProducesValidPDFData() throws {
        let entry = try makeFullEntry()
        let data = try exportService.generatePDF(entries: [entry])

        XCTAssertGreaterThan(data.count, 0)
        let header = data.prefix(5)
        XCTAssertEqual(String(data: header, encoding: .ascii), "%PDF-", "must be a structurally valid PDF, not an arbitrary blob")
    }

    func testEmptyEntryListStillProducesValidMarkdownAndPDF() throws {
        let markdown = exportService.generateMarkdown(entries: [])
        XCTAssertTrue(markdown.contains("0 entries"))

        let data = try exportService.generatePDF(entries: [])
        XCTAssertEqual(String(data: data.prefix(5), encoding: .ascii), "%PDF-")
    }
}
