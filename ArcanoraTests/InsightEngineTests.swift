//
//  InsightEngineTests.swift
//  ArcanoraTests
//
//  The highest-value file in implementation file 15, per the brief: v1.0 shipped a
//  statistically unsound "The Hermit appeared 5 times" pattern claim (a ~1-in-200,000
//  event) with no false-positive guard at all. These tests simulate thousands of genuinely
//  fair-random trials and confirm each SD-based signal's false-positive rate tracks the
//  known theoretical constant for a 1.5-SD two-tailed threshold (~13.36%) — a real
//  regression guard against a miscalibrated (or silently broken) statistics formula, not a
//  tautological "assert whatever the code currently outputs" check.
//

import XCTest
@testable import Arcanora

/// Deterministic (seeded) so the suite never flakes in CI, while still modeling a
/// genuinely uniform, unweighted distribution — xorshift64, not cryptographic, adequate
/// for a statistics test.
private struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed == 0 ? 0xdead_beef : seed }
    mutating func next() -> UInt64 {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return state
    }
}

private struct SyntheticCard {
    let slug: String
    let arcana: String
    let suit: String?
}

final class InsightEngineTests: XCTestCase {
    private static func makeSyntheticDeck() -> [SyntheticCard] {
        var deck = (0..<22).map { SyntheticCard(slug: "major-\($0)", arcana: "major", suit: nil) }
        for suit in InsightEngine.suits {
            deck += (0..<14).map { SyntheticCard(slug: "\(suit)-\($0)", arcana: "minor", suit: suit) }
        }
        return deck
    }

    /// One independent fair draw per sample (with replacement across the whole trial,
    /// matching how many small draw-without-replacement readings aggregate, across a full
    /// history, to the same marginal per-card probability as sampling with replacement).
    /// Each sample gets its own `readingID` — these tests exercise the card-counted
    /// signals (suit/arcana/reversal/repeated-card), which don't dedupe by reading.
    private static func simulateFairDraws(count: Int, deck: [SyntheticCard], generator: inout SeededGenerator, startingAt: Date = Date()) -> [DrawnCardSample] {
        (0..<count).map { index in
            let card = deck.randomElement(using: &generator)!
            let isReversed = Bool.random(using: &generator)
            return DrawnCardSample(
                readingID: UUID(),
                cardSlug: card.slug,
                arcana: card.arcana,
                suit: card.suit,
                isReversed: isReversed,
                reversalsEnabledForReading: true,
                category: nil,
                moodLabel: nil,
                drawnAt: startingAt.addingTimeInterval(Double(index))
            )
        }
    }

    // MARK: - False-positive rate calibration (the core regression guard)

    func testSingleSuitFalsePositiveRateMatchesTheTheoreticalOneAndAHalfSigmaBand() {
        let deck = Self.makeSyntheticDeck()
        var generator = SeededGenerator(seed: 1)
        let trialCount = 4_000
        let cardsPerTrial = 60

        var cupsFired = 0
        for _ in 0..<trialCount {
            let samples = Self.simulateFairDraws(count: cardsPerTrial, deck: deck, generator: &generator)
            let candidates = InsightEngine.suitDistributionCandidates(samples)
            if candidates.contains(where: { $0.summary.contains("Cups") }) {
                cupsFired += 1
            }
        }
        let observedRate = Double(cupsFired) / Double(trialCount)

        // P(|Z| >= 1.5) for a standard normal ≈ 13.36% — a single suit's proportion test
        // is one binomial test against a fixed expected rate, so this is directly
        // comparable, not an approximation-of-an-approximation.
        XCTAssertEqual(observedRate, 0.1336, accuracy: 0.035, "single-suit false-positive rate drifted from the theoretical 1.5-SD threshold — the SD formula or the threshold itself is miscalibrated")
    }

    func testMajorMinorArcanaFalsePositiveRateMatchesTheTheoreticalBand() {
        let deck = Self.makeSyntheticDeck()
        var generator = SeededGenerator(seed: 2)
        let trialCount = 4_000
        let cardsPerTrial = 60

        var fired = 0
        for _ in 0..<trialCount {
            let samples = Self.simulateFairDraws(count: cardsPerTrial, deck: deck, generator: &generator)
            if InsightEngine.majorMinorCandidate(samples) != nil { fired += 1 }
        }
        let observedRate = Double(fired) / Double(trialCount)

        XCTAssertEqual(observedRate, 0.1336, accuracy: 0.035)
    }

    func testReversalRateFalsePositiveRateMatchesTheTheoreticalBand() {
        let deck = Self.makeSyntheticDeck()
        var generator = SeededGenerator(seed: 3)
        let trialCount = 4_000
        let cardsPerTrial = 60

        var fired = 0
        for _ in 0..<trialCount {
            let samples = Self.simulateFairDraws(count: cardsPerTrial, deck: deck, generator: &generator)
            if InsightEngine.reversalRateCandidate(samples) != nil { fired += 1 }
        }
        let observedRate = Double(fired) / Double(trialCount)

        XCTAssertEqual(observedRate, 0.1336, accuracy: 0.035)
    }

    func testRepeatedCardAggregateFalsePositiveRateStaysGenuinelyRare() {
        let deck = Self.makeSyntheticDeck()
        var generator = SeededGenerator(seed: 4)
        let trialCount = 20_000

        var fired = 0
        for _ in 0..<trialCount {
            let samples = Self.simulateFairDraws(count: 30, deck: deck, generator: &generator)
            if InsightEngine.repeatedCardCandidate(samples) != nil { fired += 1 }
        }
        let observedRate = Double(fired) / Double(trialCount)

        // Independently verified (see InsightEngine.repeatedCardCandidate's doc comment):
        // "any of 78 cards hits ≥3 in 30 draws" is actually ≈42% under pure chance — the
        // brief's stated p≈0.007 is the *per-specific-card* probability, not an any-card
        // one. Requiring ≥4 instead brings the aggregate (what this test measures) down
        // to ≈4.3% by direct simulation. This test's whole job is to catch exactly the
        // miscalibration a literal "≥3, any card" reading would have shipped with — the
        // same shape of bug as v1.0's, just relocated. Accuracy is loose (Monte Carlo
        // noise) but tight enough to catch an order-of-magnitude regression.
        XCTAssertEqual(observedRate, 0.043, accuracy: 0.02)
        XCTAssertLessThan(observedRate, 0.15, "must stay a rare event, not something that fires on a large minority of trials")
    }

    // MARK: - Positive control: repeated-card detection actually works

    func testRepeatedCardFiresOnAConstructedQuadrupleWithinTheLastThirty() {
        var samples = (0..<26).map { index in
            DrawnCardSample(
                readingID: UUID(), cardSlug: "filler-\(index)", arcana: "minor", suit: "wands",
                isReversed: false, reversalsEnabledForReading: true, category: nil, moodLabel: nil,
                drawnAt: Date().addingTimeInterval(Double(index))
            )
        }
        samples += (0..<4).map { index in
            DrawnCardSample(
                readingID: UUID(), cardSlug: "the-tower", arcana: "major", suit: nil,
                isReversed: false, reversalsEnabledForReading: true, category: nil, moodLabel: nil,
                drawnAt: Date().addingTimeInterval(Double(26 + index))
            )
        }

        let candidate = InsightEngine.repeatedCardCandidate(samples)

        XCTAssertNotNil(candidate)
        XCTAssertTrue(candidate?.summary.contains("Tower") ?? false)
        XCTAssertTrue(candidate?.summary.contains("4") ?? false, "the evidence number must be stated, per §10.3")
    }

    func testRepeatedCardDoesNotFireOnOnlyThreeOccurrences() {
        var samples = (0..<27).map { index in
            DrawnCardSample(
                readingID: UUID(), cardSlug: "filler-\(index)", arcana: "minor", suit: "wands",
                isReversed: false, reversalsEnabledForReading: true, category: nil, moodLabel: nil,
                drawnAt: Date().addingTimeInterval(Double(index))
            )
        }
        samples += (0..<3).map { index in
            DrawnCardSample(
                readingID: UUID(), cardSlug: "the-tower", arcana: "major", suit: nil,
                isReversed: false, reversalsEnabledForReading: true, category: nil, moodLabel: nil,
                drawnAt: Date().addingTimeInterval(Double(27 + index))
            )
        }

        XCTAssertNil(InsightEngine.repeatedCardCandidate(samples), "3 occurrences no longer qualifies — see the threshold-correction doc comment on repeatedCardCandidate")
    }

    // MARK: - Minimum sample gating

    func testSuitDistributionRequiresAtLeastThirtyCards() {
        let deck = Self.makeSyntheticDeck()
        var generator = SeededGenerator(seed: 5)
        let samples = Self.simulateFairDraws(count: 29, deck: deck, generator: &generator)
        XCTAssertTrue(InsightEngine.suitDistributionCandidates(samples).isEmpty)
    }

    func testEvaluateReturnsNotEnoughDataBelowTenCompletedReadings() {
        let result = InsightEngine.evaluate(cardSamples: [], totalCompletedReadingCount: 9)
        guard case .notEnoughData(let count) = result else {
            return XCTFail("expected .notEnoughData, got \(result)")
        }
        XCTAssertEqual(count, 9)
    }

    func testEvaluateReturnsNothingStandsOutWhenNoSignalClearsThreshold() {
        // Constructed to sit almost exactly on the expected distribution — no signal
        // should clear 1.5 SD from a sample this close to the base rates. Each sample is
        // its own reading, one calendar day apart — spreading across distinct weekdays
        // roughly evenly, so this doesn't *also* accidentally trip the practice-rhythm
        // signal by clustering every reading within the same few seconds (and therefore
        // the same weekday) the way a naive `Date().addingTimeInterval(Double(index))`
        // spacing would.
        var globalDayOffset = 0
        func nextDrawnAt() -> Date {
            defer { globalDayOffset += 1 }
            return Date().addingTimeInterval(Double(globalDayOffset) * 86_400)
        }

        var samples: [DrawnCardSample] = []
        // 78 cards, one of each — mirrors the true deck proportions (14 per suit, 22 major) exactly.
        for suit in InsightEngine.suits {
            samples += (0..<14).map { index in
                DrawnCardSample(
                    readingID: UUID(), cardSlug: "\(suit)-\(index)", arcana: "minor", suit: suit,
                    isReversed: index % 2 == 0, reversalsEnabledForReading: true, category: nil, moodLabel: nil,
                    drawnAt: nextDrawnAt()
                )
            }
        }
        samples += (0..<22).map { index in
            DrawnCardSample(
                readingID: UUID(), cardSlug: "major-\(index)", arcana: "major", suit: nil,
                isReversed: index % 2 == 0, reversalsEnabledForReading: true, category: nil, moodLabel: nil,
                drawnAt: nextDrawnAt()
            )
        }

        let result = InsightEngine.evaluate(cardSamples: samples, totalCompletedReadingCount: 15)

        XCTAssertEqual(result, .nothingStandsOut)
    }

    // MARK: - Topic × card correlation

    func testTopicCorrelationFiresWhenACategorySkewsTowardASuit() {
        var samples: [DrawnCardSample] = []
        // Overall pool: evenly split across all 4 suits (baseline for the deviation test).
        for suit in InsightEngine.suits {
            samples += (0..<10).map { index in
                DrawnCardSample(
                    readingID: UUID(), cardSlug: "\(suit)-baseline-\(index)", arcana: "minor", suit: suit,
                    isReversed: false, reversalsEnabledForReading: true, category: "General", moodLabel: nil,
                    drawnAt: Date().addingTimeInterval(Double(index))
                )
            }
        }
        // A "Love" category that draws Cups almost exclusively.
        samples += (0..<20).map { index in
            DrawnCardSample(
                readingID: UUID(), cardSlug: "cups-love-\(index)", arcana: "minor", suit: "cups",
                isReversed: false, reversalsEnabledForReading: true, category: "Love", moodLabel: nil,
                drawnAt: Date().addingTimeInterval(Double(40 + index))
            )
        }

        let candidates = InsightEngine.topicCorrelationCandidates(samples)

        XCTAssertTrue(candidates.contains { $0.summary.contains("Love") && $0.summary.contains("Cups") })
    }

    func testTopicCorrelationRequiresAtLeastTwoCategories() {
        let samples = (0..<25).map { index in
            DrawnCardSample(
                readingID: UUID(), cardSlug: "cups-\(index)", arcana: "minor", suit: "cups",
                isReversed: false, reversalsEnabledForReading: true, category: "Love", moodLabel: nil,
                drawnAt: Date().addingTimeInterval(Double(index))
            )
        }
        XCTAssertTrue(InsightEngine.topicCorrelationCandidates(samples).isEmpty)
    }

    // MARK: - Mood × card correlation

    func testMoodCorrelationFiresAtOrAboveTheThirtyPercentFrequencyThreshold() {
        var samples: [DrawnCardSample] = []
        samples += (0..<10).map { index in
            DrawnCardSample(
                readingID: UUID(), cardSlug: "swords-\(index)", arcana: "minor", suit: "swords",
                isReversed: false, reversalsEnabledForReading: true, category: nil, moodLabel: "Anxious",
                drawnAt: Date().addingTimeInterval(Double(index))
            )
        }
        samples += (0..<5).map { index in
            DrawnCardSample(
                readingID: UUID(), cardSlug: "wands-\(index)", arcana: "minor", suit: "wands",
                isReversed: false, reversalsEnabledForReading: true, category: nil, moodLabel: "Anxious",
                drawnAt: Date().addingTimeInterval(Double(10 + index))
            )
        }

        let candidates = InsightEngine.moodCorrelationCandidates(samples)

        XCTAssertTrue(candidates.contains { $0.summary.contains("anxious") && $0.summary.contains("Swords") })
    }

    func testMoodCorrelationRequiresAtLeastFifteenMoodTaggedReadings() {
        let samples = (0..<14).map { index in
            DrawnCardSample(
                readingID: UUID(), cardSlug: "swords-\(index)", arcana: "minor", suit: "swords",
                isReversed: false, reversalsEnabledForReading: true, category: nil, moodLabel: "Anxious",
                drawnAt: Date().addingTimeInterval(Double(index))
            )
        }
        XCTAssertTrue(InsightEngine.moodCorrelationCandidates(samples).isEmpty)
    }

    // MARK: - Practice rhythm

    func testPracticeRhythmFiresWhenReadingsConcentrateOnOneWeekday() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        // A run of Sundays.
        let sundayReference = calendar.date(from: DateComponents(year: 2026, month: 8, day: 2))! // a Sunday
        let samples = (0..<12).map { weekOffset in
            DrawnCardSample(
                readingID: UUID(), cardSlug: "card-\(weekOffset)", arcana: "major", suit: nil,
                isReversed: false, reversalsEnabledForReading: true, category: nil, moodLabel: nil,
                drawnAt: calendar.date(byAdding: .day, value: weekOffset * 7, to: sundayReference)!
            )
        }

        let candidate = InsightEngine.practiceRhythmCandidate(samples)

        XCTAssertNotNil(candidate)
        XCTAssertTrue(candidate?.summary.contains("Sunday") ?? false)
    }

    // MARK: - No forward-looking language (§10.3)

    func testNoCandidateSummaryUsesPredictiveLanguage() {
        let deck = Self.makeSyntheticDeck()
        var generator = SeededGenerator(seed: 6)
        // Heavily skew the sample to force multiple signals to fire, so this test
        // actually inspects real generated copy rather than an empty candidate list.
        let skewed = (0..<60).map { index -> DrawnCardSample in
            let suit = index % 3 == 0 ? "cups" : deck.randomElement(using: &generator)!.suit
            return DrawnCardSample(
                readingID: UUID(), cardSlug: "cups-\(index)", arcana: "minor", suit: suit,
                isReversed: false, reversalsEnabledForReading: true, category: nil, moodLabel: nil,
                drawnAt: Date().addingTimeInterval(Double(index))
            )
        }
        let candidates = InsightEngine.allCandidates(skewed)
        XCTAssertFalse(candidates.isEmpty, "this test needs at least one real generated summary to inspect")

        let forbiddenPhrases = ["will", "going to", "predict", "expect you to", "next time you"]
        for candidate in candidates {
            let lowered = candidate.summary.lowercased()
            for phrase in forbiddenPhrases {
                XCTAssertFalse(lowered.contains(phrase), "\"\(candidate.summary)\" contains forward-looking language (\"\(phrase)\") — insights must be strictly descriptive")
            }
        }
    }

    func testEveryCandidateSummaryStatesANumber() {
        let deck = Self.makeSyntheticDeck()
        var generator = SeededGenerator(seed: 7)
        let skewed = (0..<60).map { index -> DrawnCardSample in
            let suit = index % 3 == 0 ? "cups" : deck.randomElement(using: &generator)!.suit
            return DrawnCardSample(
                readingID: UUID(), cardSlug: "cups-\(index)", arcana: "minor", suit: suit,
                isReversed: false, reversalsEnabledForReading: true, category: nil, moodLabel: nil,
                drawnAt: Date().addingTimeInterval(Double(index))
            )
        }
        let candidates = InsightEngine.allCandidates(skewed)
        XCTAssertFalse(candidates.isEmpty)

        for candidate in candidates {
            XCTAssertTrue(
                candidate.summary.contains(where: \.isNumber),
                "\"\(candidate.summary)\" states no number — \"a claim without its number is a horoscope\" (§10.3)"
            )
        }
    }
}
