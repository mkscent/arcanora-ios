//
//  HomeViewModelTests.swift
//  ArcanoraTests
//
//  Covers implementation file 06's explicit acceptance criteria: undrawn/drawn Daily Card
//  states, the Continue row's visibility rules, the honest (never fabricated) insight
//  progress line, and time-aware greeting text.
//

import CoreData
import XCTest
@testable import Arcanora

/// Matches `makeViewModel`'s default UTC zone below — without this, `drawEngine` (which
/// otherwise defaults to the real system timezone) and the view model under test can
/// disagree about what day "today" is whenever local time and UTC fall on different
/// calendar days, which is a real, if narrow, window every day, not a hypothetical one.
private struct UTCDrawEngineClock: DrawEngineClock {
    func now() -> Date { Date() }
    func currentTimeZone() -> TimeZone { TimeZone(identifier: "UTC")! }
}

@MainActor
final class HomeViewModelTests: XCTestCase {
    private var controller: PersistenceController!
    private var context: NSManagedObjectContext!
    private var contentRepository: ContentRepository!
    private var readingRepository: ReadingRepository!
    private var profileRepository: ProfileRepository!
    private var subscriptionStatus: SubscriptionStatusProviding!
    private var drawEngine: DrawEngine!
    private var deck: Deck!
    private var dailyCardSpread: Spread!
    private var oneCardSpread: Spread!
    private var pastPresentFutureSpread: Spread!

    override func setUpWithError() throws {
        controller = .inMemory
        context = controller.container.viewContext
        UserDefaults.standard.removeObject(forKey: "arcanora.content.loadedContentVersion")
        UserDefaults.standard.removeObject(forKey: "arcanora.readings.viewedIDs")
        try ContentLoader(context: context).loadBundledContentIfNeeded()

        contentRepository = CoreDataContentRepository(context: context)
        readingRepository = CoreDataReadingRepository(context: context)
        let userRepository = CoreDataUserRepository(context: context)
        profileRepository = CoreDataProfileRepository(context: context, userRepository: userRepository)
        subscriptionStatus = CoreDataSubscriptionStatusProvider(userRepository: userRepository)
        let preferencesRepository = CoreDataPreferencesRepository(context: context, userRepository: userRepository)
        drawEngine = DrawEngine(readingRepository: readingRepository, preferencesRepository: preferencesRepository, clock: UTCDrawEngineClock())

        deck = try XCTUnwrap(contentRepository.defaultDeck())
        dailyCardSpread = try XCTUnwrap(contentRepository.spread(slug: "daily-card"))
        oneCardSpread = try XCTUnwrap(contentRepository.spread(slug: "one-card"))
        pastPresentFutureSpread = try XCTUnwrap(contentRepository.spread(slug: "past-present-future"))
    }

    private func makeViewModel(date: Date = Date(), zone: TimeZone = TimeZone(identifier: "UTC")!) -> HomeViewModel {
        HomeViewModel(
            readingRepository: readingRepository,
            profileRepository: profileRepository,
            contentRepository: contentRepository,
            subscriptionStatus: subscriptionStatus,
            deck: deck,
            clock: { date },
            timeZone: { zone }
        )
    }

    // MARK: - Daily Card module

    func testUndrawnStateWhenNothingDrawnToday() {
        let viewModel = makeViewModel()
        viewModel.refresh()
        guard case .undrawn = viewModel.dailyCardState else {
            return XCTFail("expected undrawn state with no prior daily card")
        }
    }

    // File 20 step 3: `refresh()` keeps the widget's shared cache current on the same
    // cadence Home itself refreshes on. Skips (not fails) if this test environment can't
    // resolve the App Group container — see `WidgetSharingTests`' own note on that.
    func testRefreshWritesTheWidgetSnapshotWhenTheAppGroupContainerIsResolvable() throws {
        guard WidgetSharing.containerURL != nil else {
            throw XCTSkip("App Group container isn't resolvable in this test environment.")
        }
        try drawEngine.drawDailyCard(spread: dailyCardSpread, deck: deck)

        let viewModel = makeViewModel()
        viewModel.refresh()
        guard case .drawn(_, let readingCard, _) = viewModel.dailyCardState else {
            return XCTFail("expected drawn state once today's daily card exists")
        }

        let snapshot = WidgetSharing.readSnapshot()
        XCTAssertTrue(snapshot.isDrawn)
        XCTAssertEqual(snapshot.cardName, readingCard.card?.name)
    }

    func testDrawnStateAfterDailyCardExistsNeverOffersARedraw() throws {
        try drawEngine.drawDailyCard(spread: dailyCardSpread, deck: deck)

        let viewModel = makeViewModel()
        viewModel.refresh()
        guard case .drawn(let reading, let readingCard, let snippet) = viewModel.dailyCardState else {
            return XCTFail("expected drawn state once today's daily card exists")
        }
        XCTAssertTrue(reading.isDailyCard)
        XCTAssertNotNil(readingCard.card)
        XCTAssertFalse(snippet.isEmpty, "the traditional-meaning snippet must be available with zero network dependency")
    }

    func testDailyCardDrawnOnAnotherDeviceIsReflectedOnRefreshWithNoManualAction() throws {
        let viewModel = makeViewModel()
        viewModel.refresh()
        guard case .undrawn = viewModel.dailyCardState else { return XCTFail("expected undrawn initially") }

        // Simulate a draw arriving via CloudKit sync from another device: the record
        // simply appears in the local store between two refreshes.
        try drawEngine.drawDailyCard(spread: dailyCardSpread, deck: deck)
        viewModel.refresh()

        guard case .drawn = viewModel.dailyCardState else {
            return XCTFail("a synced-in draw must be reflected on the next refresh, no manual action required")
        }
    }

    // MARK: - Continue row

    func testContinueRowHiddenWhenNoReadingsExist() {
        let viewModel = makeViewModel()
        viewModel.refresh()
        XCTAssertNil(viewModel.continueReading)
    }

    func testContinueRowShowsUnviewedNonDailyReading() throws {
        try drawEngine.draw(spread: oneCardSpread, deck: deck, question: nil, category: nil)

        let viewModel = makeViewModel()
        viewModel.refresh()
        XCTAssertNotNil(viewModel.continueReading, "an unviewed reading must surface in Continue")
    }

    func testContinueRowHiddenOnceReadingIsViewed() throws {
        let reading = try drawEngine.draw(spread: oneCardSpread, deck: deck, question: nil, category: nil)
        ViewedReadingStore.markViewed(try XCTUnwrap(reading.id))

        let viewModel = makeViewModel()
        viewModel.refresh()
        XCTAssertNil(viewModel.continueReading, "a viewed reading with no draft journal entry must not appear in Continue")
    }

    func testContinueRowNeverShowsTheDailyCardItselfSinceItHasItsOwnAffordance() throws {
        try drawEngine.drawDailyCard(spread: dailyCardSpread, deck: deck)

        let viewModel = makeViewModel()
        viewModel.refresh()
        XCTAssertNil(viewModel.continueReading, "the Daily Card module already offers its own continue affordance")
    }

    // MARK: - Insight preview (honest progress line only)

    func testInsightPreviewShowsHonestProgressCountUnderTenReadings() throws {
        for _ in 0..<3 {
            try drawEngine.draw(spread: oneCardSpread, deck: deck, question: nil, category: nil)
        }

        let viewModel = makeViewModel()
        viewModel.refresh()
        XCTAssertEqual(viewModel.completedReadingCount, 3)
        XCTAssertEqual(viewModel.insightProgressText, "Patterns appear after 10 readings — you have 3.")
    }

    // MARK: - Greeting

    func testGreetingIsTimeAwareAndHasNoExclamationMarks() {
        let morning = makeViewModel(date: date(hour: 8))
        morning.refresh()
        XCTAssertEqual(morning.greeting, "Good morning")

        let afternoon = makeViewModel(date: date(hour: 14))
        afternoon.refresh()
        XCTAssertEqual(afternoon.greeting, "Good afternoon")

        let evening = makeViewModel(date: date(hour: 20))
        evening.refresh()
        XCTAssertEqual(evening.greeting, "Good evening")

        XCTAssertFalse(morning.greeting.contains("!"))
    }

    func testGreetingIncludesNameOnlyWhenProvided() throws {
        let withoutName = makeViewModel(date: date(hour: 9))
        withoutName.refresh()
        XCTAssertEqual(withoutName.greeting, "Good morning")

        try profileRepository.setDisplayName("Alex")
        let withName = makeViewModel(date: date(hour: 9))
        withName.refresh()
        XCTAssertEqual(withName.greeting, "Good morning, Alex")
    }

    // MARK: - Helpers

    private func date(hour: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let components = DateComponents(year: 2026, month: 8, day: 8, hour: hour)
        return calendar.date(from: components)!
    }
}
