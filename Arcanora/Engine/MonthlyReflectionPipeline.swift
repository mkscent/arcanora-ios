//
//  MonthlyReflectionPipeline.swift
//  Arcanora
//
//  §10.4 (V1.2): the monthly reflection essay is written by the AI gateway (file 10), but
//  everything it's written FROM is computed on device first. `MonthlyReflectionAggregate`
//  is the data-minimization boundary made structural, not just documented: it has no
//  field that can hold raw `JournalEntry.note` text, so `MonthlyReflectionGatewayClient`'s
//  one method — the only code path that calls the gateway — has no way to leak journal
//  prose even by accident. `recurringJournalThemes` carries single extracted keywords
//  only (via `JournalThemeExtracting`, file 15's on-device extractor), never sentences.
//

import Foundation

struct MonthlyReflectionAggregate: Equatable {
    let periodStart: Date
    let periodEnd: Date
    let readingCount: Int
    let cardsDrawnCount: Int
    /// Suit slug → this month's rate, e.g. `"cups": 0.34`.
    let suitDistribution: [String: Double]
    let majorArcanaRate: Double
    let dominantCategory: String?
    /// Mood labels only, in chronological order — never note text.
    let moodArc: [String]
    /// Extracted keywords only (see `JournalThemeExtracting.topThemes`), never raw text.
    let recurringJournalThemes: [String]
}

enum MonthlyReflectionError: Error {
    case insufficientData
    case notYetImplemented
}

protocol MonthlyReflectionGatewayClient {
    /// Takes only the aggregate — this signature *is* the data-minimization enforcement:
    /// there is no parameter here through which raw journal text could reach the gateway.
    func generateReflectionEssay(aggregate: MonthlyReflectionAggregate) async throws -> String
}

/// Honest placeholder — file 10 doesn't have a real backend in this repo (see
/// docs/ai-gateway/). Matches the `UnavailableAIInterpretationClient`/
/// `UnavailableAIConversationClient` pattern from files 08/12.
final class UnavailableMonthlyReflectionGatewayClient: MonthlyReflectionGatewayClient {
    func generateReflectionEssay(aggregate: MonthlyReflectionAggregate) async throws -> String {
        throw MonthlyReflectionError.notYetImplemented
    }
}

enum MonthlyReflectionPipeline {
    /// §10.4: generated for users with ≥8 readings in the prior month.
    static let minimumReadingsInPriorMonth = 8

    /// On-device only — no gateway call happens here. Returns `nil` (not an error) below
    /// the ≥8-reading gate, since "not enough activity this month" is an expected,
    /// non-exceptional state, not a failure.
    static func computeAggregate(
        readings: [Reading],
        journalEntries: [JournalEntry],
        themeExtractor: JournalThemeExtracting = NaturalLanguageThemeExtractor(),
        referenceDate: Date = Date(),
        calendar: Calendar = Calendar(identifier: .gregorian)
    ) -> MonthlyReflectionAggregate? {
        guard let priorMonth = previousMonthRange(containing: referenceDate, calendar: calendar) else { return nil }

        let monthReadings = readings.filter { reading in
            guard let drawnAt = reading.drawnAt, !reading.isSeededCard else { return false }
            return priorMonth.contains(drawnAt)
        }
        guard monthReadings.count >= minimumReadingsInPriorMonth else { return nil }

        let cardSamples = InsightSampleBuilder.cardSamples(from: monthReadings)
        let cardCount = cardSamples.count

        var suitDistribution: [String: Double] = [:]
        for suit in InsightEngine.suits {
            let count = cardSamples.filter { $0.suit == suit }.count
            suitDistribution[suit] = cardCount > 0 ? Double(count) / Double(cardCount) : 0
        }
        let majorArcanaRate = cardCount > 0
            ? Double(cardSamples.filter { $0.arcana == "major" }.count) / Double(cardCount)
            : 0

        let categoryTallies = Dictionary(grouping: monthReadings.compactMap(\.category), by: { $0 }).mapValues(\.count)
        let dominantCategory = categoryTallies.max(by: { $0.value < $1.value })?.key

        let monthEntries = journalEntries.filter { entry in
            guard let createdAt = entry.createdAt else { return false }
            return priorMonth.contains(createdAt)
        }
        let moodArc = monthEntries
            .sorted { ($0.createdAt ?? .distantPast) < ($1.createdAt ?? .distantPast) }
            .compactMap(\.mood?.label)

        let journalSamples = InsightSampleBuilder.journalSamples(from: monthEntries)
        let recurringThemes = themeExtractor.topThemes(from: journalSamples, limit: 3)

        return MonthlyReflectionAggregate(
            periodStart: priorMonth.lowerBound,
            periodEnd: priorMonth.upperBound,
            readingCount: monthReadings.count,
            cardsDrawnCount: cardCount,
            suitDistribution: suitDistribution,
            majorArcanaRate: majorArcanaRate,
            dominantCategory: dominantCategory,
            moodArc: moodArc,
            recurringJournalThemes: recurringThemes
        )
    }

    /// The only function in this file that calls the gateway — its own parameter list
    /// (`[Reading]`, `[JournalEntry]`) still exists here only to *compute* the aggregate;
    /// once computed, `gatewayClient.generateReflectionEssay` is called with the aggregate
    /// alone (see that protocol's doc comment for why that's the actual enforcement).
    static func generateReflection(
        readings: [Reading],
        journalEntries: [JournalEntry],
        gatewayClient: MonthlyReflectionGatewayClient,
        themeExtractor: JournalThemeExtracting = NaturalLanguageThemeExtractor(),
        referenceDate: Date = Date()
    ) async throws -> String {
        guard let aggregate = computeAggregate(
            readings: readings, journalEntries: journalEntries,
            themeExtractor: themeExtractor, referenceDate: referenceDate
        ) else {
            throw MonthlyReflectionError.insufficientData
        }
        return try await gatewayClient.generateReflectionEssay(aggregate: aggregate)
    }

    static func previousMonthRange(containing referenceDate: Date, calendar: Calendar) -> Range<Date>? {
        guard
            let startOfThisMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: referenceDate)),
            let startOfPriorMonth = calendar.date(byAdding: .month, value: -1, to: startOfThisMonth)
        else { return nil }
        return startOfPriorMonth..<startOfThisMonth
    }
}
