//
//  JournalEngagementSignalProviding.swift
//  Arcanora
//
//  §15's reflection-reminder category is "targeted at users who draw but rarely journal."
//  Neither file 13 (`JournalRepository`) nor file 15 (`InsightEngine`/`ReadingRepository`)
//  defined a "draws but rarely journals" signal before this — this is where it's defined,
//  coordinating both repositories directly rather than guessing at the condition
//  independently, per the implementation brief's explicit instruction.
//

import Foundation

protocol JournalEngagementSignalProviding {
    func drawsButRarelyJournals(now: Date) throws -> Bool
}

struct CoreDataJournalEngagementSignalProvider: JournalEngagementSignalProviding {
    /// A 30-day window is long enough to smooth over a quiet week, short enough that the
    /// signal reflects current behavior rather than the user's entire history.
    static let lookbackDays = 30
    /// Below this many readings in the window, there isn't enough signal to say anything
    /// — a user with 2 readings and 0 journal entries hasn't demonstrated a *pattern* of
    /// skipping the journal, just a small sample.
    static let minimumReadingsToQualify = 5
    /// "Rarely" journals: fewer than this fraction of readings in the window have a
    /// corresponding journal entry.
    static let maximumJournalRatio = 0.2

    private let readingRepository: ReadingRepository
    private let journalRepository: JournalRepository

    init(readingRepository: ReadingRepository, journalRepository: JournalRepository) {
        self.readingRepository = readingRepository
        self.journalRepository = journalRepository
    }

    func drawsButRarelyJournals(now: Date) throws -> Bool {
        let cutoff = Calendar.current.date(byAdding: .day, value: -Self.lookbackDays, to: now) ?? now

        let recentReadingCount = try readingRepository.readingsForAnalysis()
            .filter { ($0.drawnAt ?? .distantPast) >= cutoff }
            .count
        guard recentReadingCount >= Self.minimumReadingsToQualify else { return false }

        let recentJournalCount = try journalRepository.entries(includeArchived: true, includeDeleted: false)
            .filter { ($0.createdAt ?? .distantPast) >= cutoff }
            .count

        let ratio = Double(recentJournalCount) / Double(recentReadingCount)
        return ratio <= Self.maximumJournalRatio
    }
}
