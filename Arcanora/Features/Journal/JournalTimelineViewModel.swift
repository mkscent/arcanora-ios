//
//  JournalTimelineViewModel.swift
//  Arcanora
//
//  §7.6 step 1: entries grouped by month, quiet/diary-like rows. Step 8's free-tier 30-day
//  visibility limit is presentation-layer here — `searchEntries` never date-filters for
//  tier reasons (see its doc comment), this view model is what turns "older than 30 days"
//  into a locked row instead of an absent one.
//

import Combine
import Foundation

struct JournalEntryRow: Identifiable, Equatable {
    let id: UUID
    let date: Date
    let reading: Reading?
    let readingCards: [ReadingCard]
    let titleText: String
    let moodLabel: String?
    let isFavourite: Bool
    /// Free-tier 30-day history limit (step 8) — the row still renders (never hidden),
    /// just non-navigable with a lock affordance.
    let isLocked: Bool

    static func == (lhs: JournalEntryRow, rhs: JournalEntryRow) -> Bool {
        lhs.id == rhs.id && lhs.date == rhs.date && lhs.titleText == rhs.titleText
            && lhs.moodLabel == rhs.moodLabel && lhs.isFavourite == rhs.isFavourite && lhs.isLocked == rhs.isLocked
    }
}

struct JournalMonthSection: Identifiable, Equatable {
    let id: String
    let title: String
    let rows: [JournalEntryRow]
}

@MainActor
final class JournalTimelineViewModel: ObservableObject {
    static let lockedRowMessage = "Entries older than 30 days are part of Premium history. Upgrade to browse your full journal."

    @Published private(set) var sections: [JournalMonthSection] = []
    @Published private(set) var isEmpty = false
    @Published var searchQuery: String = "" { didSet { reload() } }
    @Published var favouritesOnly: Bool = false { didSet { reload() } }
    @Published var dateRange: ClosedRange<Date>? { didSet { reload() } }
    @Published var moodFilterID: UUID? { didSet { reload() } }
    @Published var cardFilterID: UUID? { didSet { reload() } }
    @Published var lockedRowTapMessage: String?

    private let journalRepository: JournalRepository
    private let entitlementGate: EntitlementGate
    private let deletionService: DeletionService
    private let clock: () -> Date

    private static let monthKeyFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM"
        return formatter
    }()

    private static let monthTitleFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "LLLL yyyy"
        return formatter
    }()

    init(
        journalRepository: JournalRepository,
        entitlementGate: EntitlementGate,
        deletionService: DeletionService,
        clock: @escaping () -> Date = Date.init
    ) {
        self.journalRepository = journalRepository
        self.entitlementGate = entitlementGate
        self.deletionService = deletionService
        self.clock = clock
    }

    func load() {
        reload()
    }

    func reload() {
        let filter = JournalSearchFilter(
            query: searchQuery.isEmpty ? nil : searchQuery,
            dateRange: dateRange,
            cardID: cardFilterID,
            spreadID: nil,
            moodID: moodFilterID,
            favouritesOnly: favouritesOnly,
            includeArchived: false
        )
        let entries = (try? journalRepository.searchEntries(filter)) ?? []
        isEmpty = entries.isEmpty
        sections = Self.group(entries: entries, entitlementGate: entitlementGate, now: clock())
    }

    /// Returns `false` for a locked row without setting `lockedRowTapMessage` itself — the
    /// §6.10 Locked-state requirement is that tapping opens the *paywall* with context, so
    /// the view routes to that first and only falls back to `lockedRowTapMessage`'s alert
    /// when no paywall presenter is wired (mirroring `beginExport()`'s own fallback).
    func handleRowTapped(_ row: JournalEntryRow) -> Bool {
        !row.isLocked
    }

    func delete(entryID: UUID) {
        try? deletionService.deleteEntry(id: entryID)
        reload()
    }

    private static func group(entries: [JournalEntry], entitlementGate: EntitlementGate, now: Date) -> [JournalMonthSection] {
        var buckets: [String: (title: String, rows: [JournalEntryRow])] = [:]
        var order: [String] = []

        for entry in entries {
            let date = entry.createdAt ?? now
            let key = monthKeyFormatter.string(from: date)
            let isLocked = !((try? entitlementGate.isJournalHistoryVisible(entryDate: date)) ?? true)

            let row = JournalEntryRow(
                id: entry.id ?? UUID(),
                date: date,
                reading: entry.reading,
                readingCards: (entry.reading?.cards ?? []).sorted { $0.positionIndex < $1.positionIndex },
                titleText: titleText(for: entry),
                moodLabel: entry.mood?.label,
                isFavourite: entry.isFavourite,
                isLocked: isLocked
            )

            if buckets[key] == nil {
                buckets[key] = (monthTitleFormatter.string(from: date), [])
                order.append(key)
            }
            buckets[key]?.rows.append(row)
        }

        return order.map { key in
            let bucket = buckets[key]!
            return JournalMonthSection(id: key, title: bucket.title, rows: bucket.rows)
        }
    }

    private static func titleText(for entry: JournalEntry) -> String {
        if let question = entry.reading?.question, !question.isEmpty {
            return question
        }
        if let note = entry.note, let firstLine = note.split(separator: "\n").first, !firstLine.isEmpty {
            return String(firstLine)
        }
        return entry.reading?.spreadNameSnapshot ?? "Reading"
    }
}
