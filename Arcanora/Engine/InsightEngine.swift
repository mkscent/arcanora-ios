//
//  InsightEngine.swift
//  Arcanora
//
//  §10: the on-device statistics engine replacing v1.0's unsound "The Hermit appeared 5
//  times" (a ~1-in-200,000 event misrepresented as a pattern). Every signal source is an
//  independent, pure, Core-Data-free function over plain value types, specifically so the
//  statistics regression suite (the highest-value part of this file, per the brief) can
//  simulate thousands of fair-random trials in milliseconds.
//
//  Data-capture audit (step 1, done before writing any of this): every field every signal
//  source below needs already exists from files 01/03/12/13/14 — `Reading.drawnAt`,
//  `.sequenceNumber`, `.category`, `.reversalsEnabledSnapshot`, `.isSeededCard` (file 14,
//  excluded below), `ReadingCard.isReversed`/`.drawnAt`, `Card.arcana`/`.suit`,
//  `JournalEntry.note`/`.mood`/`.createdAt`, `Mood.label`. No retrofit gap found — nothing
//  blocking to raise.
//

import Foundation

// MARK: - Input samples

/// One drawn card, flattened from `Reading`/`ReadingCard`/`Card` — no Core Data type
/// appears anywhere in this file below `InsightSampleBuilder`.
struct DrawnCardSample: Equatable {
    let readingID: UUID
    let cardSlug: String
    let arcana: String
    let suit: String?
    let isReversed: Bool
    let reversalsEnabledForReading: Bool
    let category: String?
    let moodLabel: String?
    let drawnAt: Date
}

struct JournalEntrySample: Equatable {
    let noteText: String?
    let moodLabel: String?
    let createdAt: Date
}

// MARK: - Output

enum InsightType: String {
    case suitDistribution
    case majorMinorArcana
    case topicCardCorrelation
    case moodCardCorrelation
    case journalThemes
    case reversalRate
    case repeatedCard
    case practiceRhythm
}

struct InsightCandidate: Equatable {
    let type: InsightType
    /// Always states its evidence number (§10.3 — "a claim without its number is a
    /// horoscope"). Strictly descriptive — no forward-looking language; audited in the
    /// statistics test suite via a phrase-pattern check, not just by convention.
    let summary: String
    let detail: String?
    /// Ranks candidates against each other only — not a single calibrated statistic
    /// across signal types. SD-based signals use |z| (qualifies at ≥1.5); frequency-based
    /// signals use observedRate/0.30 (qualifies at ≥1.0). The PRD specifies each
    /// threshold independently but never a cross-type ranking function, so this is a
    /// deliberate, documented approximation, not a precise equivalence.
    let strength: Double
    let sampleSize: Int
}

enum InsightResult: Equatable {
    case notEnoughData(completedReadings: Int)
    case nothingStandsOut
    case insight(InsightCandidate)
}

enum InsightEngine {
    static let engineVersion = "1.0"
    static let minimumCompletedReadings = 10

    static let minimumCardsForDistribution = 30
    static let minimumReadingsForTopicCorrelation = 20
    static let minimumCategoriesForTopicCorrelation = 2
    static let minimumReadingsWithMood = 15
    /// A per-mood-bucket floor beneath the shared 15-reading gate — the brief specifies
    /// only the overall minimum, not per-bucket granularity; without some floor, a mood
    /// tagged on just 2–3 readings could report "100% Cups" despite the overall pool
    /// clearing 15. Chosen as a third of the overall minimum, documented here rather than
    /// silently baked into the arithmetic below.
    static let minimumReadingsPerMoodBucket = 5
    static let minimumJournalEntries = 10
    static let minimumReadingsForRhythm = 10

    static let sdThreshold = 1.5
    static let frequencyThreshold = 0.30

    static let suitBaseRate = 14.0 / 78.0
    static let majorArcanaBaseRate = 22.0 / 78.0
    static let reversalBaseRate = 0.5
    static let weekdayBaseRate = 1.0 / 7.0
    static let suits = ["wands", "cups", "swords", "pentacles"]

    // MARK: - Entry points

    /// Card-derived signals only — journal themes need `JournalThemeExtracting` (a
    /// separate file/concern) and are combined in by `InsightOrchestrator`, not here.
    static func evaluate(
        cardSamples: [DrawnCardSample],
        totalCompletedReadingCount: Int
    ) -> InsightResult {
        rank(candidates: allCandidates(cardSamples), totalCompletedReadingCount: totalCompletedReadingCount)
    }

    static func rank(candidates: [InsightCandidate], totalCompletedReadingCount: Int) -> InsightResult {
        guard totalCompletedReadingCount >= minimumCompletedReadings else {
            return .notEnoughData(completedReadings: totalCompletedReadingCount)
        }
        guard let strongest = candidates.max(by: { $0.strength < $1.strength }) else {
            return .nothingStandsOut
        }
        return .insight(strongest)
    }

    static func allCandidates(_ samples: [DrawnCardSample]) -> [InsightCandidate] {
        var candidates: [InsightCandidate] = []
        candidates.append(contentsOf: suitDistributionCandidates(samples))
        if let c = majorMinorCandidate(samples) { candidates.append(c) }
        if let c = reversalRateCandidate(samples) { candidates.append(c) }
        if let c = repeatedCardCandidate(samples) { candidates.append(c) }
        candidates.append(contentsOf: topicCorrelationCandidates(samples))
        candidates.append(contentsOf: moodCorrelationCandidates(samples))
        if let c = practiceRhythmCandidate(samples) { candidates.append(c) }
        return candidates
    }

    // MARK: - Shared statistical primitive

    /// Normal approximation to a binomial proportion test. Every caller enforces n≥30
    /// (or, for topic/mood correlation, gates on ≥20/≥15 *readings* which run several
    /// cards each) — comfortably within the usual np≥5 / n(1-p)≥5 rule of thumb for the
    /// base rates used here (0.14–0.5).
    static func standardDeviations(observed count: Int, sampleSize n: Int, expectedRate p: Double) -> Double {
        guard n > 0, p > 0, p < 1 else { return 0 }
        let expectedCount = Double(n) * p
        let variance = Double(n) * p * (1 - p)
        guard variance > 0 else { return 0 }
        return (Double(count) - expectedCount) / variance.squareRoot()
    }

    private static func percentString(_ rate: Double) -> String {
        String(format: "%.0f%%", (rate * 100).rounded())
    }

    /// One representative sample per reading (category/mood/drawnAt are reading-level
    /// facts duplicated across every card in that reading in this flat structure) —
    /// what the *reading*-counted minimums (topic correlation, mood correlation, practice
    /// rhythm) gate against, as opposed to the *card*-counted minimums (suit, arcana,
    /// reversal, repeated-card).
    static func distinctReadings(_ samples: [DrawnCardSample]) -> [DrawnCardSample] {
        var seen = Set<UUID>()
        var result: [DrawnCardSample] = []
        for sample in samples.sorted(by: { $0.drawnAt < $1.drawnAt }) where seen.insert(sample.readingID).inserted {
            result.append(sample)
        }
        return result
    }

    // MARK: - Suit distribution (§10.1: 14/78 ≈ 18%, min 30 cards)

    static func suitDistributionCandidates(_ samples: [DrawnCardSample]) -> [InsightCandidate] {
        guard samples.count >= minimumCardsForDistribution else { return [] }
        return suits.compactMap { suit in
            let observed = samples.filter { $0.suit == suit }.count
            let sd = standardDeviations(observed: observed, sampleSize: samples.count, expectedRate: suitBaseRate)
            guard abs(sd) >= sdThreshold else { return nil }
            let rate = Double(observed) / Double(samples.count)
            let direction = sd > 0 ? "well above" : "well below"
            return InsightCandidate(
                type: .suitDistribution,
                summary: "You've drawn \(suit.capitalized) in \(percentString(rate)) of your readings — \(direction) the usual \(percentString(suitBaseRate)).",
                detail: "Based on \(samples.count) cards drawn.",
                strength: abs(sd),
                sampleSize: samples.count
            )
        }
    }

    // MARK: - Major vs Minor Arcana (§10.1: base rate 28.2%, min 30 cards)

    static func majorMinorCandidate(_ samples: [DrawnCardSample]) -> InsightCandidate? {
        guard samples.count >= minimumCardsForDistribution else { return nil }
        let observed = samples.filter { $0.arcana == "major" }.count
        let sd = standardDeviations(observed: observed, sampleSize: samples.count, expectedRate: majorArcanaBaseRate)
        guard abs(sd) >= sdThreshold else { return nil }
        let rate = Double(observed) / Double(samples.count)
        let direction = sd > 0 ? "well above" : "well below"
        return InsightCandidate(
            type: .majorMinorArcana,
            summary: "Major Arcana cards have shown up in \(percentString(rate)) of your readings — \(direction) the usual \(percentString(majorArcanaBaseRate)).",
            detail: "Based on \(samples.count) cards drawn.",
            strength: abs(sd),
            sampleSize: samples.count
        )
    }

    // MARK: - Reversal rate (§10.1: base rate 50%, min 30 cards)

    static func reversalRateCandidate(_ allSamples: [DrawnCardSample]) -> InsightCandidate? {
        // A reversals-off reading contributes zero reversed cards by construction — that's
        // a setting, not evidence, so it's excluded from this specific sample.
        let samples = allSamples.filter(\.reversalsEnabledForReading)
        guard samples.count >= minimumCardsForDistribution else { return nil }
        let observed = samples.filter(\.isReversed).count
        let sd = standardDeviations(observed: observed, sampleSize: samples.count, expectedRate: reversalBaseRate)
        guard abs(sd) >= sdThreshold else { return nil }
        let rate = Double(observed) / Double(samples.count)
        let direction = sd > 0 ? "well above" : "well below"
        return InsightCandidate(
            type: .reversalRate,
            summary: "\(percentString(rate)) of your cards have come up reversed — \(direction) the usual 50%.",
            detail: "Based on \(samples.count) cards drawn with reversals enabled.",
            strength: abs(sd),
            sampleSize: samples.count
        )
    }

    // MARK: - Repeated card (§10.1: min 30 cards)

    /// The brief states "≥3 occurrences within the last 30 drawn cards (p≈0.007)" — that
    /// probability is correct for one *specific* card (verified: a specific card hitting
    /// ≥3 in 30 draws from 78 is a binomial(30, 1/78) tail of ≈0.0066, matching the
    /// brief's number almost exactly). But this signal, structurally, has to check *all*
    /// 78 cards each time (it doesn't know in advance which card would be "of interest")
    /// — and "does any of 78 cards hit ≥3 in 30 draws" is a completely different, far more
    /// common event: verified by direct simulation at ≈42% under pure fair-random chance.
    /// Using the literal "≥3" threshold here would make this the single most over-firing
    /// signal in the whole engine — precisely the v1.0 failure mode this file exists to
    /// fix, just relocated rather than solved. Requiring ≥4 instead brings the *aggregate*
    /// (any-of-78) rate down to ≈4.3% (also verified by simulation), in the same range as
    /// the other signals' individual ~13% false-positive rates rather than wildly above
    /// them. This is a deliberate correction to a brief that specifies a per-card
    /// probability for what has to be an any-card check, not a literal reading of "≥3."
    static func repeatedCardCandidate(_ samples: [DrawnCardSample]) -> InsightCandidate? {
        guard samples.count >= minimumCardsForDistribution else { return nil }
        let last30 = Array(samples.sorted { $0.drawnAt < $1.drawnAt }.suffix(30))
        let counts = Dictionary(grouping: last30, by: \.cardSlug).mapValues(\.count)
        guard let top = counts.max(by: { $0.value < $1.value }), top.value >= 4 else { return nil }
        let displayName = top.key.replacingOccurrences(of: "-", with: " ").capitalized
        return InsightCandidate(
            type: .repeatedCard,
            summary: "\(displayName) has come up \(top.value) times in your last \(last30.count) cards — a roughly 1-in-1,750 event for that card by chance.",
            detail: "Based on your last \(last30.count) cards drawn.",
            // A fixed-rule signal, not SD-scaled — pinned above the SD threshold's
            // typical range (~1.5–4) so a genuine ≥4-in-30 repeat always outranks a
            // borderline SD signal, matching its much lower base rate.
            strength: 5.0 + Double(top.value),
            sampleSize: last30.count
        )
    }

    // MARK: - Topic × card correlation (§10.1: user's own distribution, min 20 readings across ≥2 categories)

    /// Interpreted as: within a category, does a suit's card-occurrence rate deviate from
    /// this user's *own* overall rate for that suit (not the fixed population base rate)?
    /// Framed at the suit level rather than individual card — a single card's per-category
    /// sample is almost always too small to test meaningfully; a suit's isn't.
    static func topicCorrelationCandidates(_ samples: [DrawnCardSample]) -> [InsightCandidate] {
        let categorizedCards = samples.filter { $0.category != nil }
        let categorizedReadings = distinctReadings(categorizedCards)
        let categories = Set(categorizedReadings.compactMap(\.category))
        guard
            categorizedReadings.count >= minimumReadingsForTopicCorrelation,
            categories.count >= minimumCategoriesForTopicCorrelation
        else { return [] }

        let overallCardCount = categorizedCards.count

        return categories.flatMap { category -> [InsightCandidate] in
            let categoryReadingIDs = Set(categorizedReadings.filter { $0.category == category }.map(\.readingID))
            let withinCategoryCards = categorizedCards.filter { categoryReadingIDs.contains($0.readingID) }
            guard !withinCategoryCards.isEmpty else { return [] }

            return suits.compactMap { suit -> InsightCandidate? in
                let overallRate = Double(categorizedCards.filter { $0.suit == suit }.count) / Double(overallCardCount)
                guard overallRate > 0 else { return nil }
                let withinCount = withinCategoryCards.filter { $0.suit == suit }.count
                let sd = standardDeviations(observed: withinCount, sampleSize: withinCategoryCards.count, expectedRate: overallRate)
                guard abs(sd) >= sdThreshold else { return nil }
                let withinRate = Double(withinCount) / Double(withinCategoryCards.count)
                let direction = sd > 0 ? "more often" : "less often"
                return InsightCandidate(
                    type: .topicCardCorrelation,
                    summary: "In your \(category) readings, \(suit.capitalized) shows up \(direction) than usual — \(percentString(withinRate)) vs. your overall \(percentString(overallRate)).",
                    detail: "Based on \(categoryReadingIDs.count) \(category) readings.",
                    strength: abs(sd),
                    sampleSize: categoryReadingIDs.count
                )
            }
        }
    }

    // MARK: - Mood × card correlation (§10.3: "journal/mood-derived" ⇒ frequency threshold, min 15 readings with mood)

    static func moodCorrelationCandidates(_ samples: [DrawnCardSample]) -> [InsightCandidate] {
        let moodCards = samples.filter { $0.moodLabel != nil }
        let moodReadings = distinctReadings(moodCards)
        guard moodReadings.count >= minimumReadingsWithMood else { return [] }

        let moods = Set(moodReadings.compactMap(\.moodLabel))
        return moods.flatMap { mood -> [InsightCandidate] in
            let moodReadingIDs = Set(moodReadings.filter { $0.moodLabel == mood }.map(\.readingID))
            guard moodReadingIDs.count >= minimumReadingsPerMoodBucket else { return [] }
            let withinMoodCards = moodCards.filter { moodReadingIDs.contains($0.readingID) }

            return suits.compactMap { suit -> InsightCandidate? in
                let rate = Double(withinMoodCards.filter { $0.suit == suit }.count) / Double(withinMoodCards.count)
                guard rate >= frequencyThreshold else { return nil }
                return InsightCandidate(
                    type: .moodCardCorrelation,
                    summary: "When you're feeling \(mood.lowercased()), \(suit.capitalized) shows up in \(percentString(rate)) of your readings.",
                    detail: "Based on \(moodReadingIDs.count) readings tagged \(mood).",
                    strength: rate / frequencyThreshold,
                    sampleSize: moodReadingIDs.count
                )
            }
        }
    }

    // MARK: - Practice rhythm (§10.1: when/how often, min 10 readings)

    /// Weekday concentration vs. a uniform 1-in-7 expectation — reuses the same SD
    /// machinery as the card-derived signals, since "do you draw on the same day
    /// disproportionately" is the same shape of question as "do you draw the same suit
    /// disproportionately."
    static func practiceRhythmCandidate(_ samples: [DrawnCardSample]) -> InsightCandidate? {
        let readings = distinctReadings(samples)
        guard readings.count >= minimumReadingsForRhythm else { return nil }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        // Fixed, not the device/test-run locale — `weekdaySymbols` below must always
        // return full English day names ("Sunday"), not whatever abbreviated or
        // localized form the current locale happens to produce.
        calendar.locale = Locale(identifier: "en_US_POSIX")
        let weekdayCounts = Dictionary(grouping: readings) { calendar.component(.weekday, from: $0.drawnAt) }
            .mapValues(\.count)
        guard let top = weekdayCounts.max(by: { $0.value < $1.value }) else { return nil }

        let sd = standardDeviations(observed: top.value, sampleSize: readings.count, expectedRate: weekdayBaseRate)
        guard abs(sd) >= sdThreshold else { return nil }

        let rate = Double(top.value) / Double(readings.count)
        let weekdayName = calendar.weekdaySymbols[top.key - 1]
        return InsightCandidate(
            type: .practiceRhythm,
            summary: "You tend to draw cards on \(weekdayName)s — \(percentString(rate)) of your readings land on that day.",
            detail: "Based on \(readings.count) readings.",
            strength: abs(sd),
            sampleSize: readings.count
        )
    }
}

// MARK: - Core Data adapter

enum InsightSampleBuilder {
    /// Excludes file 14's seeded ("Read with this card") draws — never evidence of the
    /// shuffle's natural distribution. Clarification cards (file 12) ARE included: they're
    /// drawn through the same fair RNG as any other card, just conditionally requested —
    /// the draw itself isn't biased, only the decision to ask for one might be, which the
    /// PRD doesn't ask this file to address.
    static func cardSamples(from readings: [Reading]) -> [DrawnCardSample] {
        readings.filter { !$0.isSeededCard }.flatMap { reading -> [DrawnCardSample] in
            guard let readingID = reading.id else { return [] }
            let moodLabel = reading.journalEntry?.mood?.label
            return reading.cards.compactMap { readingCard -> DrawnCardSample? in
                guard
                    let card = readingCard.card,
                    let slug = card.slug,
                    let arcana = card.arcana,
                    let drawnAt = readingCard.drawnAt
                else { return nil }
                return DrawnCardSample(
                    readingID: readingID,
                    cardSlug: slug,
                    arcana: arcana,
                    suit: card.suit,
                    isReversed: readingCard.isReversed,
                    reversalsEnabledForReading: reading.reversalsEnabledSnapshot,
                    category: reading.category,
                    moodLabel: moodLabel,
                    drawnAt: drawnAt
                )
            }
        }
    }

    static func journalSamples(from entries: [JournalEntry]) -> [JournalEntrySample] {
        entries.compactMap { entry in
            guard let createdAt = entry.createdAt else { return nil }
            return JournalEntrySample(noteText: entry.note, moodLabel: entry.mood?.label, createdAt: createdAt)
        }
    }
}
