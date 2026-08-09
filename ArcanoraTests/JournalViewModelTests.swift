//
//  JournalViewModelTests.swift
//  ArcanoraTests
//
//  Covers implementation file 13's view-model behavior: month grouping, the free-tier
//  30-day history lock (rows stay visible, never absent — step 8), the composer's
//  save path (mood/tags/optimistic local write), and the entry-detail view model's
//  reading/conversation/clarification-card rendering plus lazy entry creation for a
//  reading reached without ever going through the composer (Home's "Recent reading" row).
//

import CoreData
import XCTest
@testable import Arcanora

private final class FakeSubscriptionStatus: SubscriptionStatusProviding {
    var premium = false
    func isPremium() throws -> Bool { premium }
}

@MainActor
final class JournalViewModelTests: XCTestCase {
    private var controller: PersistenceController!
    private var context: NSManagedObjectContext!
    private var contentRepository: ContentRepository!
    private var readingRepository: ReadingRepository!
    private var journalRepository: JournalRepository!
    private var conversationRepository: AIConversationRepository!
    private var subscriptionStatus: FakeSubscriptionStatus!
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
        subscriptionStatus = FakeSubscriptionStatus()

        deck = try XCTUnwrap(contentRepository.defaultDeck())
        oneCardSpread = try XCTUnwrap(contentRepository.spread(slug: "one-card"))
    }

    private func makeReading(question: String? = nil, cardSlug: String = "the-fool") throws -> Reading {
        let cardRequest = Card.fetchRequest()
        cardRequest.predicate = NSPredicate(format: "slug == %@", cardSlug)
        cardRequest.fetchLimit = 1
        let card = try XCTUnwrap(context.fetch(cardRequest).first)

        return try readingRepository.createReading(
            spread: oneCardSpread, deck: deck, question: question, category: nil,
            isDailyCard: false, readingLocalDate: nil, reversalsEnabled: true,
            drawnCards: [DrawnCard(card: card, positionIndex: 0, positionLabel: "Your question", isReversed: false)]
        )
    }

    private func makeTimelineViewModel() -> JournalTimelineViewModel {
        JournalTimelineViewModel(
            journalRepository: journalRepository,
            entitlementGate: EntitlementGate(readingRepository: readingRepository, subscriptionStatus: subscriptionStatus),
            deletionService: JournalDeletionService(journalRepository: journalRepository)
        )
    }

    // MARK: - JournalTimelineViewModel

    func testEntriesGroupByMonth() throws {
        let reading = try makeReading(question: "This month")
        try journalRepository.createEntry(reading: reading, note: nil, mood: nil, tags: [])

        let viewModel = makeTimelineViewModel()
        viewModel.load()

        XCTAssertEqual(viewModel.sections.count, 1)
        XCTAssertEqual(viewModel.sections.first?.rows.count, 1)
        XCTAssertFalse(viewModel.isEmpty)
    }

    func testFreeTierLocksEntriesOlderThanThirtyDaysButKeepsThemVisible() throws {
        let reading = try makeReading(question: "An old reading")
        let entry = try journalRepository.createEntry(reading: reading, note: nil, mood: nil, tags: [])
        entry.createdAt = Date().addingTimeInterval(-40 * 24 * 60 * 60)
        try context.save()

        subscriptionStatus.premium = false
        let freeViewModel = makeTimelineViewModel()
        freeViewModel.load()
        let freeRow = try XCTUnwrap(freeViewModel.sections.first?.rows.first)
        XCTAssertTrue(freeRow.isLocked, "older than 30 days on free tier must be locked")
        XCTAssertFalse(freeViewModel.handleRowTapped(freeRow), "a locked row must not permit navigation")
        // §6.10 Locked state: naming the limit and routing to the paywall is the view's
        // job (JournalTimelineView routes through `onPaywallTriggered`, falling back to
        // `lockedRowTapMessage`'s alert only when no presenter is wired) — this view model
        // only needs to supply the message content and refuse navigation, which the two
        // assertions above and below cover.
        XCTAssertFalse(JournalTimelineViewModel.lockedRowMessage.isEmpty, "the message the view surfaces (via paywall or fallback alert) must name the limit")

        subscriptionStatus.premium = true
        let premiumViewModel = makeTimelineViewModel()
        premiumViewModel.load()
        let premiumRow = try XCTUnwrap(premiumViewModel.sections.first?.rows.first)
        XCTAssertFalse(premiumRow.isLocked, "premium has no history limit")
    }

    func testDeleteRemovesEntryFromTheTimeline() throws {
        let reading = try makeReading()
        let entry = try journalRepository.createEntry(reading: reading, note: "Delete me", mood: nil, tags: [])

        let viewModel = makeTimelineViewModel()
        viewModel.load()
        XCTAssertEqual(viewModel.sections.first?.rows.count, 1)

        viewModel.delete(entryID: try XCTUnwrap(entry.id))

        XCTAssertTrue(viewModel.isEmpty)
    }

    // MARK: - JournalComposerViewModel

    func testComposerSaveCreatesEntryWithNoteMoodAndTags() throws {
        let reading = try makeReading()
        let moods = try journalRepository.availableMoods()
        let curatedTags = try journalRepository.availableTags()

        let viewModel = JournalComposerViewModel(
            reading: reading, reflectionQuestion: "What does this ask of you?",
            journalRepository: journalRepository, moods: moods, curatedTags: curatedTags
        )
        viewModel.note = "This felt true."
        viewModel.selectedMoodLabel = "Hopeful"
        viewModel.tagInput = "growth"
        viewModel.addTypedTag()

        let saved = try XCTUnwrap(viewModel.save())

        XCTAssertEqual(saved.note, "This felt true.")
        XCTAssertEqual(saved.mood?.label, "Hopeful")
        XCTAssertEqual((saved.tags as? Set<Tag>)?.compactMap(\.label), ["growth"])
        XCTAssertEqual(saved.reading?.id, reading.id)
        XCTAssertTrue(viewModel.tagInput.isEmpty, "the input field clears once the tag is added")
    }

    func testComposerSaveWithEmptyNoteStoresNilNotEmptyString() throws {
        let reading = try makeReading()
        let viewModel = JournalComposerViewModel(
            reading: reading, reflectionQuestion: nil, journalRepository: journalRepository,
            moods: try journalRepository.availableMoods(), curatedTags: []
        )
        viewModel.note = "   "

        let saved = try XCTUnwrap(viewModel.save())
        XCTAssertNil(saved.note)
    }

    func testComposerToggleTagAddsThenRemoves() {
        let viewModel = JournalComposerViewModel(
            reading: nil, reflectionQuestion: nil, journalRepository: journalRepository, moods: [], curatedTags: []
        )
        viewModel.toggleTag("Love")
        XCTAssertTrue(viewModel.selectedTagLabels.contains("Love"))
        viewModel.toggleTag("Love")
        XCTAssertFalse(viewModel.selectedTagLabels.contains("Love"))
    }

    // MARK: - JournalEntryDetailViewModel

    func testDetailViewModelLoadsCardsQuestionInterpretationAndFollowUpsExcludingTheSeed() throws {
        let reading = try makeReading(question: "What should I focus on?")
        let conversation = try conversationRepository.createConversation(
            for: reading,
            firstMessage: AIMessageDraft(role: .assistant, content: "The interpretation.", modelTier: "mid", tokenCount: 3)
        )
        try conversationRepository.appendMessage(to: conversation, draft: AIMessageDraft(role: .user, content: "Tell me more?", modelTier: nil, tokenCount: 2))
        try conversationRepository.appendMessage(to: conversation, draft: AIMessageDraft(role: .assistant, content: "Here's more.", modelTier: "mid", tokenCount: 2))

        let viewModel = JournalEntryDetailViewModel(reading: reading, journalRepository: journalRepository, contentRepository: contentRepository)

        XCTAssertEqual(viewModel.question, "What should I focus on?")
        XCTAssertEqual(viewModel.readingCards.count, 1)
        XCTAssertEqual(viewModel.interpretationText, "The interpretation.")
        XCTAssertEqual(viewModel.conversationTurns.map(\.content), ["Tell me more?", "Here's more."])
        XCTAssertFalse(viewModel.hasEntry)
    }

    func testDetailViewModelFlagsClarificationCards() throws {
        let reading = try makeReading()
        let drawEngine = DrawEngine(readingRepository: readingRepository, preferencesRepository: CoreDataPreferencesRepository(context: context, userRepository: CoreDataUserRepository(context: context)))
        try drawEngine.drawClarificationCard(into: reading, deck: deck)

        let viewModel = JournalEntryDetailViewModel(reading: reading, journalRepository: journalRepository, contentRepository: contentRepository)

        XCTAssertEqual(viewModel.readingCards.count, 2)
        XCTAssertTrue(viewModel.readingCards.contains { $0.isClarification })
    }

    func testCreateEntryIfNeededTransitionsFromNoEntryToHavingOne() throws {
        let reading = try makeReading()
        let viewModel = JournalEntryDetailViewModel(reading: reading, journalRepository: journalRepository, contentRepository: contentRepository)
        XCTAssertFalse(viewModel.hasEntry)

        viewModel.createEntryIfNeeded(journalRepository: journalRepository)

        XCTAssertTrue(viewModel.hasEntry)
    }

    func testSaveNotePersistsThroughTheRepository() throws {
        let reading = try makeReading()
        let viewModel = JournalEntryDetailViewModel(reading: reading, journalRepository: journalRepository, contentRepository: contentRepository)
        viewModel.createEntryIfNeeded(journalRepository: journalRepository)

        viewModel.note = "An edited reflection."
        viewModel.saveNote()

        let reloaded = JournalEntryDetailViewModel(reading: reading, journalRepository: journalRepository, contentRepository: contentRepository)
        XCTAssertEqual(reloaded.note, "An edited reflection.")
    }

    func testToggleFavouriteFlipsState() throws {
        let reading = try makeReading()
        let viewModel = JournalEntryDetailViewModel(reading: reading, journalRepository: journalRepository, contentRepository: contentRepository)
        viewModel.createEntryIfNeeded(journalRepository: journalRepository)
        XCTAssertFalse(viewModel.isFavourite)

        viewModel.toggleFavourite()

        XCTAssertTrue(viewModel.isFavourite)
    }
}
