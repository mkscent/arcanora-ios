//
//  InsightOrchestrator.swift
//  Arcanora
//
//  §11.2: every computation is persisted as an `InsightRun` (what was computed, when,
//  against what sample), so any surfaced insight can be explained/audited later — not
//  optional bookkeeping. This is the one place that ties the pure `InsightEngine` to Core
//  Data: fetch → compute → persist every candidate (surfaced or not) → return the result
//  file 06's stub (and, eventually, V1.2's UI) actually renders.
//

import CoreData
import Foundation

@MainActor
struct InsightOrchestrator {
    private let readingRepository: ReadingRepository
    private let journalRepository: JournalRepository
    private let insightRepository: InsightRepository
    private let themeExtractor: JournalThemeExtracting

    init(
        readingRepository: ReadingRepository,
        journalRepository: JournalRepository,
        insightRepository: InsightRepository,
        themeExtractor: JournalThemeExtracting = NaturalLanguageThemeExtractor()
    ) {
        self.readingRepository = readingRepository
        self.journalRepository = journalRepository
        self.insightRepository = insightRepository
        self.themeExtractor = themeExtractor
    }

    /// Runs every signal source against the current local store, persists an `InsightRun`
    /// recording every candidate considered (not just the surfaced one — that's what makes
    /// a later audit possible), and returns the result to render.
    @discardableResult
    func runAndPersist() throws -> InsightResult {
        let readings = try readingRepository.readingsForAnalysis()
        let entries = try journalRepository.entries(includeArchived: true, includeDeleted: false)
        let totalCompleted = try readingRepository.totalReadingCount()

        let cardSamples = InsightSampleBuilder.cardSamples(from: readings)
        let journalSamples = InsightSampleBuilder.journalSamples(from: entries)

        var candidates = InsightEngine.allCandidates(cardSamples)
        if let themeCandidate = themeExtractor.extractThemeCandidate(from: journalSamples) {
            candidates.append(themeCandidate)
        }

        let result = InsightEngine.rank(candidates: candidates, totalCompletedReadingCount: totalCompleted)
        let surfaced: InsightCandidate? = {
            guard case .insight(let candidate) = result else { return nil }
            return candidate
        }()

        let drafts = candidates.map { candidate in
            InsightDraft(
                type: candidate.type.rawValue,
                summary: candidate.summary,
                detail: candidate.detail,
                deviationScore: candidate.strength,
                sampleSize: candidate.sampleSize,
                isSurfaced: candidate == surfaced
            )
        }
        try insightRepository.recordRun(
            sampleReadingCount: readings.count,
            sampleJournalCount: entries.count,
            engineVersion: InsightEngine.engineVersion,
            insights: drafts
        )

        return result
    }
}
