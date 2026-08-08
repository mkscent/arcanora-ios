//
//  DrawEngine.swift
//  Arcanora
//
//  The single most-executed code path in the app (§8). Cryptographically random,
//  draw-without-replacement, independent-per-card reversals, and Daily Card determinism
//  that survives crashes, reinstalls, and timezone changes. [DECISION D-3]: built strictly
//  for the fair/uniform recommendation — no weighting toward question, interests, or
//  history, not even behind a future flag. §10's statistics assume a genuinely fair deck.
//
//  Owns randomization and persistence ordering only. The reveal *animation* is file 04's
//  concern; the reading flow UI is file 05's; this engine just guarantees that by the time
//  either of those run, the draw is already committed, immutable, and correct.
//

import CoreData
import Foundation

enum DrawEngineError: Error, Equatable {
    case noPositions
    case insufficientCards(available: Int, required: Int)
}

/// A daily card is either freshly drawn or already existed for today. `.alreadyDrawn`
/// covers both "the user genuinely already drew today" and "the app was killed mid-reveal
/// and this is the same commit-before-reveal record" (§8.2) — from the engine's
/// perspective these are identical: a Reading already exists, so no draw happens. File 05
/// uses this distinction to decide whether to play the full reveal ceremony or show the
/// card already-revealed with a replay option.
enum DailyCardOutcome {
    case newDraw(Reading)
    case alreadyDrawn(Reading)
}

/// Injected so Daily Card determinism tests (§8.2) never depend on the real system clock
/// or the test machine's timezone. Production code always uses `.system`.
protocol DrawEngineClock {
    func now() -> Date
    func currentTimeZone() -> TimeZone
}

struct SystemDrawEngineClock: DrawEngineClock {
    func now() -> Date { Date() }
    func currentTimeZone() -> TimeZone { .current }
}

final class DrawEngine {
    struct DrawnPosition {
        let card: Card
        let position: SpreadPosition
        let isReversed: Bool
    }

    private let readingRepository: ReadingRepository
    private let preferencesRepository: PreferencesRepository
    private let clock: DrawEngineClock

    init(
        readingRepository: ReadingRepository,
        preferencesRepository: PreferencesRepository,
        clock: DrawEngineClock = SystemDrawEngineClock()
    ) {
        self.readingRepository = readingRepository
        self.preferencesRepository = preferencesRepository
        self.clock = clock
    }

    // MARK: - Daily Card (§8.2)

    /// Every case in §8.2's table funnels through this one gate: a new draw only ever
    /// happens when no daily-card Reading is on-or-after today's local date. Nothing else
    /// in this type can reach `ReadingRepository.createReading` for a daily card, so no
    /// code path here can ever produce a second Reading for the same (user, local day).
    @discardableResult
    func drawDailyCard(spread: Spread, deck: Deck) throws -> DailyCardOutcome {
        let today = Self.localDateString(for: clock.now(), timeZone: clock.currentTimeZone())

        // Anchored to the stored draw-day, not re-evaluated against the live timezone: if
        // the most recent daily card's date is today or later, no second card is granted —
        // this also covers a timezone change that would otherwise make "today" appear to
        // have not happened yet, or happened twice (§8.2 "Timezone change mid-day").
        if let latest = try readingRepository.latestDailyCard(),
           let latestDate = latest.readingLocalDate,
           latestDate >= today {
            return .alreadyDrawn(latest)
        }

        let reading = try performDraw(
            spread: spread,
            deck: deck,
            question: nil,
            category: nil,
            isDailyCard: true,
            readingLocalDate: today
        )
        return .newDraw(reading)
    }

    // MARK: - Any other spread

    /// One Card, Past/Present/Future, and every other P0 spread. No spread-specific
    /// branching anywhere in this type — everything reads from `spread.positions`, which
    /// is what makes a custom spread (V1.1) an additive data change, not an engine change.
    @discardableResult
    func draw(spread: Spread, deck: Deck, question: String?, category: String?) throws -> Reading {
        try performDraw(
            spread: spread,
            deck: deck,
            question: question,
            category: category,
            isDailyCard: false,
            readingLocalDate: nil
        )
    }

    private func performDraw(
        spread: Spread,
        deck: Deck,
        question: String?,
        category: String?,
        isDailyCard: Bool,
        readingLocalDate: String?
    ) throws -> Reading {
        let reversalsEnabled = try preferencesRepository.currentPreferences().reversalsEnabled
        let drawn = try Self.randomDraw(spread: spread, deck: deck, reversalsEnabled: reversalsEnabled)

        // Commit before reveal (§8.1): this call is itself the commit — `createReading`
        // writes immutably and enqueues to CloudKit sync before this method returns, and
        // nothing downstream (file 04's reveal, file 05's flow) runs before that happens.
        return try readingRepository.createReading(
            spread: spread,
            deck: deck,
            question: question,
            category: category,
            isDailyCard: isDailyCard,
            readingLocalDate: readingLocalDate,
            reversalsEnabled: reversalsEnabled,
            drawnCards: drawn.enumerated().map { index, item in
                DrawnCard(
                    card: item.card,
                    positionIndex: index,
                    positionLabel: item.position.label ?? "",
                    isReversed: item.isReversed
                )
            }
        )
    }

    // MARK: - Clarification card (§7.5, file 12)

    /// The AI follow-up sheet's clarification-card flow, drawn through this same engine
    /// and the same `SystemRandomNumberGenerator` as every other draw — no special-cased
    /// randomness (per this file's own header rule). Excludes cards already present in
    /// this reading so a clarification can never duplicate an existing draw, and uses the
    /// reading's own `reversalsEnabledSnapshot` rather than live preferences, so a
    /// clarification's reversal rule always matches the reading it's clarifying even if
    /// the user has changed their preference since.
    @discardableResult
    func drawClarificationCard(into reading: Reading, deck: Deck) throws -> ReadingCard {
        let deckCards = (deck.cards as? Set<Card>) ?? []
        let alreadyDrawnCardIDs = Set(reading.cards.compactMap(\.card?.id))
        let available = deckCards.filter { card in
            guard let id = card.id else { return true }
            return !alreadyDrawnCardIDs.contains(id)
        }
        guard !available.isEmpty else {
            throw DrawEngineError.insufficientCards(available: 0, required: 1)
        }

        var rng = SystemRandomNumberGenerator()
        guard let card = available.shuffled(using: &rng).first else {
            throw DrawEngineError.insufficientCards(available: 0, required: 1)
        }
        let isReversed = reading.reversalsEnabledSnapshot && Bool.random(using: &rng)

        return try readingRepository.addClarificationCard(to: reading, card: card, isReversed: isReversed)
    }

    // MARK: - Seeded card (§7.7, file 14)

    /// The encyclopedia's "Read with this card" action: the card is the user's choice, not
    /// a random draw. Still an independent reversal coin flip, per reversal preferences,
    /// same as every other draw — only the card identity is non-random. Persisted with
    /// `isSeededCard: true` so file 15's frequency statistics can exclude it; a forced
    /// card is never evidence of what the shuffle actually produces.
    @discardableResult
    func drawSeeded(card: Card, spread: Spread, deck: Deck, question: String?, category: String?) throws -> Reading {
        let positions = ((spread.positions as? Set<SpreadPosition>) ?? []).sorted { $0.index < $1.index }
        guard let position = positions.first else { throw DrawEngineError.noPositions }

        let reversalsEnabled = try preferencesRepository.currentPreferences().reversalsEnabled
        var rng = SystemRandomNumberGenerator()
        let isReversed = reversalsEnabled && Bool.random(using: &rng)

        return try readingRepository.createReading(
            spread: spread, deck: deck, question: question, category: category,
            isDailyCard: false, readingLocalDate: nil, reversalsEnabled: reversalsEnabled,
            drawnCards: [DrawnCard(card: card, positionIndex: 0, positionLabel: position.label ?? "", isReversed: isReversed)],
            isSeededCard: true
        )
    }

    // MARK: - Randomization

    /// Pure and side-effect-free so it can be unit-tested (uniformity, no-duplicates,
    /// reversal independence) without touching Core Data at all. Always
    /// `SystemRandomNumberGenerator` — never seeded, never derived from anything about the
    /// user, never exposed as an injectable parameter, so it can never quietly become
    /// reproducible or weighted.
    static func randomDraw(spread: Spread, deck: Deck, reversalsEnabled: Bool) throws -> [DrawnPosition] {
        let positions = ((spread.positions as? Set<SpreadPosition>) ?? []).sorted { $0.index < $1.index }
        guard !positions.isEmpty else { throw DrawEngineError.noPositions }

        let deckCards = (deck.cards as? Set<Card>) ?? []
        guard deckCards.count >= positions.count else {
            throw DrawEngineError.insufficientCards(available: deckCards.count, required: positions.count)
        }

        var rng = SystemRandomNumberGenerator()
        // Draw-without-replacement: shuffle the whole deck, take the first N. A duplicate
        // card in a spread is a bug (§8.1), and this makes one structurally impossible.
        let shuffled = deckCards.shuffled(using: &rng)

        return zip(positions, shuffled.prefix(positions.count)).map { position, card in
            // Independent coin flip per card, not per spread.
            DrawnPosition(card: card, position: position, isReversed: reversalsEnabled && Bool.random(using: &rng))
        }
    }

    static func localDateString(for date: Date, timeZone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", components.year ?? 0, components.month ?? 0, components.day ?? 0)
    }
}
