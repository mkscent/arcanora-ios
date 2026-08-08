//
//  DrawEngineTests.swift
//  ArcanoraTests
//
//  Covers implementation file 03's explicit requirements: draw-without-replacement at
//  scale, a uniformity sanity check, reversal independence, every §8.2 Daily Card case as
//  a discrete test against an injectable clock, and that changing the reversal toggle
//  never rewrites an existing ReadingCard.
//

import CoreData
import XCTest
@testable import Arcanora

private final class MockDrawEngineClock: DrawEngineClock {
    var date: Date
    var zone: TimeZone

    init(date: Date, zone: TimeZone = TimeZone(identifier: "UTC")!) {
        self.date = date
        self.zone = zone
    }

    func now() -> Date { date }
    func currentTimeZone() -> TimeZone { zone }
}

final class DrawEngineTests: XCTestCase {
    private var controller: PersistenceController!
    private var context: NSManagedObjectContext!
    private var contentRepository: ContentRepository!
    private var readingRepository: ReadingRepository!
    private var preferencesRepository: PreferencesRepository!
    private var deck: Deck!
    private var oneCardSpread: Spread!
    private var dailyCardSpread: Spread!
    private var pastPresentFutureSpread: Spread!

    override func setUpWithError() throws {
        controller = .inMemory
        context = controller.container.viewContext
        UserDefaults.standard.removeObject(forKey: "arcanora.content.loadedContentVersion")
        try ContentLoader(context: context).loadBundledContentIfNeeded()

        contentRepository = CoreDataContentRepository(context: context)
        readingRepository = CoreDataReadingRepository(context: context)
        let userRepository = CoreDataUserRepository(context: context)
        preferencesRepository = CoreDataPreferencesRepository(context: context, userRepository: userRepository)

        deck = try XCTUnwrap(contentRepository.defaultDeck())
        oneCardSpread = try XCTUnwrap(contentRepository.spread(slug: "one-card"))
        dailyCardSpread = try XCTUnwrap(contentRepository.spread(slug: "daily-card"))
        pastPresentFutureSpread = try XCTUnwrap(contentRepository.spread(slug: "past-present-future"))
    }

    private func makeEngine(clock: DrawEngineClock = SystemDrawEngineClock()) -> DrawEngine {
        DrawEngine(readingRepository: readingRepository, preferencesRepository: preferencesRepository, clock: clock)
    }

    private func makeSyntheticSpread(positionCount: Int) -> Spread {
        let spread = Spread(context: context)
        spread.id = UUID()
        spread.slug = "test-synthetic-\(positionCount)"
        spread.name = "Synthetic \(positionCount)-card"
        spread.cardCount = Int32(positionCount)
        for index in 0..<positionCount {
            let position = SpreadPosition(context: context)
            position.id = UUID()
            position.index = Int32(index)
            position.label = "Position \(index)"
            position.spread = spread
        }
        return spread
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int, zone: TimeZone) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let components = DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)
        return calendar.date(from: components)!
    }

    // MARK: - Draw-without-replacement at scale

    func testCelticCrossSizedDrawsNeverDuplicateWithinASpread() throws {
        let tenCardSpread = makeSyntheticSpread(positionCount: 10)

        for _ in 0..<1_000 {
            let drawn = try DrawEngine.randomDraw(spread: tenCardSpread, deck: deck, reversalsEnabled: true)
            let cardIDs = drawn.map { $0.card.id }
            XCTAssertEqual(Set(cardIDs).count, drawn.count, "a duplicate card within one spread is a bug (§8.1)")
        }
    }

    func testInsufficientDeckSizeThrowsRatherThanDuplicating() throws {
        let tooManyPositions = makeSyntheticSpread(positionCount: 79)
        XCTAssertThrowsError(try DrawEngine.randomDraw(spread: tooManyPositions, deck: deck, reversalsEnabled: true)) { error in
            XCTAssertEqual(error as? DrawEngineError, .insufficientCards(available: 78, required: 79))
        }
    }

    // MARK: - Uniformity (sanity check, not a strict proof)

    func testDrawDistributionIsRoughlyUniformOverManySamples() throws {
        var counts: [UUID: Int] = [:]
        let sampleSize = 7_800 // 100x expectation per card across 78 cards

        for _ in 0..<sampleSize {
            let drawn = try DrawEngine.randomDraw(spread: oneCardSpread, deck: deck, reversalsEnabled: false)
            let cardID = try XCTUnwrap(drawn.first?.card.id)
            counts[cardID, default: 0] += 1
        }

        XCTAssertEqual(counts.keys.count, 78, "every card should appear at least once across 7,800 draws")

        let expected = Double(sampleSize) / 78.0
        let chiSquare = counts.values.reduce(0.0) { total, observed in
            let diff = Double(observed) - expected
            return total + (diff * diff) / expected
        }
        // Critical value for 77 degrees of freedom at p = 0.001 is ~140. This is a sanity
        // check that the draw isn't obviously broken (e.g. always favoring a subset of
        // cards), not a rigorous statistical proof of fairness.
        XCTAssertLessThan(chiSquare, 140, "distribution looks too skewed to be a fair, uniform draw")
    }

    // MARK: - Reversal independence

    func testReversalRateIsRoughlyFiftyPercentWhenEnabled() throws {
        var reversedCount = 0
        let sampleSize = 4_000

        for _ in 0..<sampleSize {
            let drawn = try DrawEngine.randomDraw(spread: oneCardSpread, deck: deck, reversalsEnabled: true)
            if drawn[0].isReversed { reversedCount += 1 }
        }

        let rate = Double(reversedCount) / Double(sampleSize)
        XCTAssertEqual(rate, 0.5, accuracy: 0.05, "reversal is an independent 50/50 coin flip per card")
    }

    func testReversalsNeverOccurWhenDisabled() throws {
        for _ in 0..<500 {
            let drawn = try DrawEngine.randomDraw(spread: pastPresentFutureSpread, deck: deck, reversalsEnabled: false)
            XCTAssertTrue(drawn.allSatisfy { !$0.isReversed })
        }
    }

    func testReversalIsIndependentPerCardWithinASpread() throws {
        // Independence, not correlation: over many 3-card draws, the fraction of spreads
        // where all three cards share the same orientation should be close to 2 * 0.5^3 =
        // 0.25 (all-upright + all-reversed), not systematically higher (which would
        // indicate a per-spread coin flip instead of per-card) or lower.
        var allSameOrientationCount = 0
        let sampleSize = 2_000

        for _ in 0..<sampleSize {
            let drawn = try DrawEngine.randomDraw(spread: pastPresentFutureSpread, deck: deck, reversalsEnabled: true)
            let orientations = Set(drawn.map(\.isReversed))
            if orientations.count == 1 { allSameOrientationCount += 1 }
        }

        let rate = Double(allSameOrientationCount) / Double(sampleSize)
        XCTAssertEqual(rate, 0.25, accuracy: 0.06)
    }

    // MARK: - §8.2 Daily Card determinism, one discrete test per row

    func testNotYetDrawnTodayProducesNewDraw() throws {
        let engine = makeEngine(clock: MockDrawEngineClock(date: date(2026, 8, 8, 9, 0, zone: .init(identifier: "UTC")!)))
        let outcome = try engine.drawDailyCard(spread: dailyCardSpread, deck: deck)
        guard case .newDraw = outcome else {
            return XCTFail("expected a new draw when nothing has been drawn today")
        }
    }

    func testAlreadyDrawnTodayReturnsExistingReadingNeverANewOne() throws {
        let clock = MockDrawEngineClock(date: date(2026, 8, 8, 9, 0, zone: .init(identifier: "UTC")!))
        let engine = makeEngine(clock: clock)

        let first = try engine.drawDailyCard(spread: dailyCardSpread, deck: deck)
        guard case .newDraw(let firstReading) = first else { return XCTFail("expected first call to draw") }

        clock.date = date(2026, 8, 8, 18, 0, zone: .init(identifier: "UTC")!) // later the same day
        let second = try engine.drawDailyCard(spread: dailyCardSpread, deck: deck)
        guard case .alreadyDrawn(let secondReading) = second else {
            return XCTFail("a second call the same day must never produce a new draw")
        }
        XCTAssertEqual(secondReading.id, firstReading.id)

        let allDailyReadings = try context.fetch(Reading.fetchRequest())
        XCTAssertEqual(allDailyReadings.filter { $0.isDailyCard }.count, 1)
    }

    func testAppKilledMidRevealRelaunchShowsSameCardNotANewDraw() throws {
        // The record is persisted at commit, before the reveal animation runs (§8.1), so
        // "killed mid-reveal" and "relaunched" is indistinguishable from a fresh process
        // just re-checking today's state — which is exactly what a second DrawEngine
        // instance (simulating a relaunch) against the same store does here.
        let clock = MockDrawEngineClock(date: date(2026, 8, 8, 9, 0, zone: .init(identifier: "UTC")!))
        let firstEngineInstance = makeEngine(clock: clock)
        let original = try firstEngineInstance.drawDailyCard(spread: dailyCardSpread, deck: deck)
        guard case .newDraw(let originalReading) = original else { return XCTFail("expected initial draw") }

        let relaunchedEngineInstance = makeEngine(clock: clock)
        let afterRelaunch = try relaunchedEngineInstance.drawDailyCard(spread: dailyCardSpread, deck: deck)
        guard case .alreadyDrawn(let restoredReading) = afterRelaunch else {
            return XCTFail("relaunch must show the already-committed card, never redraw")
        }
        XCTAssertEqual(restoredReading.id, originalReading.id)
        XCTAssertNotNil(restoredReading.completedAt, "the card is already revealed/complete; file 05 offers a replay, not a new draw")
    }

    func testReinstallAnonymousNoBackupBehavesAsUndrawnNotAsAnError() throws {
        // No local Reading exists at all — the engine has nothing to restore. It must not
        // throw or produce a special error state; it behaves exactly like a brand-new user
        // (file 06 shows the undrawn "Draw today's card" state either way).
        let clock = MockDrawEngineClock(date: date(2026, 8, 8, 9, 0, zone: .init(identifier: "UTC")!))
        let engine = makeEngine(clock: clock)
        let outcome = try engine.drawDailyCard(spread: dailyCardSpread, deck: deck)
        guard case .newDraw = outcome else {
            return XCTFail("with no local history, a draw must proceed as a normal first draw")
        }
    }

    func testTimezoneChangeMidDayDoesNotGrantASecondCard() throws {
        let losAngeles = TimeZone(identifier: "America/Los_Angeles")!
        let tokyo = TimeZone(identifier: "Asia/Tokyo")!

        // Draw just after midnight in Tokyo (ahead of LA). At that same real instant, LA's
        // wall clock still reads the previous day.
        let clock = MockDrawEngineClock(date: date(2026, 8, 9, 1, 0, zone: tokyo), zone: tokyo)
        let engine = makeEngine(clock: clock)
        let first = try engine.drawDailyCard(spread: dailyCardSpread, deck: deck)
        guard case .newDraw(let firstReading) = first else { return XCTFail("expected first draw") }
        XCTAssertEqual(firstReading.readingLocalDate, "2026-08-09")

        // Fly to LA without any real time passing: LA's naively-computed "today" for this
        // same instant is 2026-08-08 — a day *before* the stored draw-day. Without the
        // stored-date guard, comparing against the live device date alone could look like
        // "a new day" and grant a second card; it must not.
        clock.zone = losAngeles
        let second = try engine.drawDailyCard(spread: dailyCardSpread, deck: deck)
        guard case .alreadyDrawn(let secondReading) = second else {
            return XCTFail("a timezone change must never grant a second card")
        }
        XCTAssertEqual(secondReading.id, firstReading.id)
    }

    func testDrawAtTwoMinutesBeforeMidnightBelongsToThatDay() throws {
        let utc = TimeZone(identifier: "UTC")!
        let clock = MockDrawEngineClock(date: date(2026, 8, 8, 23, 58, zone: utc), zone: utc)
        let engine = makeEngine(clock: clock)

        let lateNight = try engine.drawDailyCard(spread: dailyCardSpread, deck: deck)
        guard case .newDraw(let reading) = lateNight else { return XCTFail("expected a draw at 23:58") }
        XCTAssertEqual(reading.readingLocalDate, "2026-08-08")

        // Two minutes later, past local midnight: a new card becomes available. No
        // dampening window — this is accepted PRD behavior.
        clock.date = date(2026, 8, 9, 0, 0, zone: utc)
        let justAfterMidnight = try engine.drawDailyCard(spread: dailyCardSpread, deck: deck)
        guard case .newDraw(let nextReading) = justAfterMidnight else {
            return XCTFail("a new local day must make a new card available, even two minutes later")
        }
        XCTAssertEqual(nextReading.readingLocalDate, "2026-08-09")
        XCTAssertNotEqual(nextReading.id, reading.id)
    }

    func testMissedDaysAreAbsentWithNoBackfill() throws {
        let utc = TimeZone(identifier: "UTC")!
        let clock = MockDrawEngineClock(date: date(2026, 8, 1, 9, 0, zone: utc), zone: utc)
        let engine = makeEngine(clock: clock)

        _ = try engine.drawDailyCard(spread: dailyCardSpread, deck: deck)

        // Five days pass with no draws in between.
        clock.date = date(2026, 8, 6, 9, 0, zone: utc)
        let outcome = try engine.drawDailyCard(spread: dailyCardSpread, deck: deck)
        guard case .newDraw(let reading) = outcome else { return XCTFail("expected a normal draw on day 6") }
        XCTAssertEqual(reading.readingLocalDate, "2026-08-06")

        let allDailyReadings = try context.fetch(Reading.fetchRequest()).filter { $0.isDailyCard }
        XCTAssertEqual(allDailyReadings.count, 2, "no backfill records for the missed days — absence is valid state")
        XCTAssertEqual(Set(allDailyReadings.compactMap(\.readingLocalDate)), ["2026-08-01", "2026-08-06"])
    }

    // MARK: - Reversal toggle affects only future draws

    func testChangingReversalToggleNeverRewritesExistingReadingCards() throws {
        try preferencesRepository.setReversalsEnabled(true)
        let engine = makeEngine()

        let firstReading = try engine.draw(spread: pastPresentFutureSpread, deck: deck, question: "Q1", category: nil)
        let originalOrientations = firstReading.cards
            .sorted { $0.positionIndex < $1.positionIndex }
            .map(\.isReversed)

        try preferencesRepository.setReversalsEnabled(false)
        let secondReading = try engine.draw(spread: pastPresentFutureSpread, deck: deck, question: "Q2", category: nil)
        XCTAssertTrue(secondReading.cards.allSatisfy { !$0.isReversed }, "the new toggle value applies to future draws")

        let refetchedFirst = try XCTUnwrap(readingRepository.reading(id: XCTUnwrap(firstReading.id)))
        let refetchedOrientations = refetchedFirst.cards
            .sorted { $0.positionIndex < $1.positionIndex }
            .map(\.isReversed)
        XCTAssertEqual(refetchedOrientations, originalOrientations, "existing ReadingCard.isReversed values must never change retroactively")
    }
}
