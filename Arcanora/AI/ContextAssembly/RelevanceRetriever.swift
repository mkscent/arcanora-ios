//
//  RelevanceRetriever.swift
//  Arcanora
//
//  Client-side retrieval for the History and Journal layers (§9.2), keyword/structured
//  matching only for P0 — card overlap, topic-category match, tag match, recency. No
//  embeddings, no CoreML model ([DECISION D-9] — that's an explicit V1.2 upgrade path if
//  retrieval quality proves insufficient, not something to partially build now). Runs
//  entirely on device, synchronously, fast enough not to delay file 05's beat-2 dispatch.
//

import CoreData
import Foundation

@MainActor
struct RelevanceRetriever {
    private let readingRepository: ReadingRepository
    private let journalRepository: JournalRepository
    private let clock: () -> Date

    /// History and Journal candidates outside this window are never eligible, regardless
    /// of relevance (§9.2 condition (c)).
    private static let recencyWindow: TimeInterval = 90 * 24 * 60 * 60
    /// Wide enough to find a relevant match within the 90-day window for an active user
    /// without scanning the user's entire history on every interpretation request.
    private static let candidateSearchLimit = 100

    init(readingRepository: ReadingRepository, journalRepository: JournalRepository, clock: @escaping () -> Date = Date.init) {
        self.readingRepository = readingRepository
        self.journalRepository = journalRepository
        self.clock = clock
    }

    /// §9.2 history gating — all three must hold, checked in order so the cheap count
    /// check short-circuits before any scoring work: (a) ≥5 prior readings exist, (b) a
    /// candidate clears the relevance threshold (card overlap or topic-category match),
    /// (c) it's within 90 days. Returns up to 3, most relevant first.
    func relevantPriorReadings(for reading: Reading, maxCount: Int = 3) throws -> [Reading] {
        let totalCount = try readingRepository.totalReadingCount()
        let priorCount = totalCount - 1 // the reading being interpreted is already persisted
        guard priorCount >= 5 else { return [] }

        let cutoff = clock().addingTimeInterval(-Self.recencyWindow)
        let currentCardSlugs = Set(reading.cards.compactMap { $0.card?.slug })
        let currentCategory = reading.category

        let candidates = try readingRepository.recentReadings(limit: Self.candidateSearchLimit)
            .filter { $0.id != reading.id }
            .filter { ($0.drawnAt ?? .distantPast) >= cutoff }

        let scored: [(reading: Reading, score: Int)] = candidates.compactMap { candidate in
            let overlap = currentCardSlugs.intersection(candidate.cards.compactMap { $0.card?.slug }).count
            let categoryMatch = currentCategory != nil && candidate.category == currentCategory
            guard overlap > 0 || categoryMatch else { return nil }
            // Card overlap is the stronger signal — weighted well above a bare category match.
            return (candidate, overlap * 10 + (categoryMatch ? 1 : 0))
        }

        let ranked = scored.sorted { lhs, rhs in
            if lhs.score != rhs.score { return lhs.score > rhs.score }
            return (lhs.reading.drawnAt ?? .distantPast) > (rhs.reading.drawnAt ?? .distantPast)
        }

        return ranked.prefix(maxCount).map(\.reading)
    }

    /// Journal excerpts are gated the same way as History (§9.2 step 6: "gated (step 2)")
    /// — this is only ever called once that gate has already passed and consent is
    /// granted; it does not re-check the ≥5-prior-readings condition itself.
    func relevantJournalExcerpts(for reading: Reading, maxCount: Int = 2) throws -> [JournalEntry] {
        let cutoff = clock().addingTimeInterval(-Self.recencyWindow)
        let currentCategory = reading.category
        let currentCardSlugs = Set(reading.cards.compactMap { $0.card?.slug })

        let entries = try journalRepository.entries(includeArchived: false, includeDeleted: false)
            .filter { ($0.createdAt ?? .distantPast) >= cutoff }
            .filter { !($0.note ?? "").isEmpty }

        let scored: [(entry: JournalEntry, score: Int)] = entries.compactMap { entry in
            let linkedReading = entry.reading
            let categoryMatch = currentCategory != nil && linkedReading?.category == currentCategory
            let cardOverlap = Set(linkedReading?.cards.compactMap { $0.card?.slug } ?? []).intersection(currentCardSlugs).count
            let tagMatch = ((entry.tags as? Set<Tag>) ?? []).contains { tag in
                guard let label = tag.label, let category = currentCategory else { return false }
                return label.caseInsensitiveCompare(category) == .orderedSame
            }
            guard categoryMatch || cardOverlap > 0 || tagMatch else { return nil }
            return (entry, cardOverlap * 10 + (categoryMatch ? 2 : 0) + (tagMatch ? 1 : 0))
        }

        let ranked = scored.sorted { lhs, rhs in
            if lhs.score != rhs.score { return lhs.score > rhs.score }
            return (lhs.entry.createdAt ?? .distantPast) > (rhs.entry.createdAt ?? .distantPast)
        }

        return ranked.prefix(maxCount).map(\.entry)
    }
}
