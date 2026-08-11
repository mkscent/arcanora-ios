//
//  HomeViewModel.swift
//  Arcanora
//
//  §7.3: Home has one job — get the user into today's reading in one tap. Everything here
//  is a read of already-persisted state; nothing on this screen ever draws a card itself
//  (that's file 05, launched from here).
//

import Combine
import CoreData
import Foundation

enum DailyCardHomeState {
    case loading
    case undrawn
    case drawn(reading: Reading, readingCard: ReadingCard, meaningSnippet: String)
}

@MainActor
final class HomeViewModel: ObservableObject {
    /// Insights are never surfaced before this many completed readings — the honest
    /// progress line references the same number (§10.3, §7.3).
    static let insightThreshold = 10

    @Published private(set) var greeting: String = ""
    @Published private(set) var dailyCardState: DailyCardHomeState = .loading
    @Published private(set) var continueReading: Reading?
    @Published private(set) var recentReading: Reading?
    @Published private(set) var completedReadingCount: Int = 0
    /// Consecutive local days, ending today (or yesterday, if today's Daily Card hasn't
    /// been drawn yet — a streak isn't broken until the day actually ends) with a Daily
    /// Card drawn. Real, derived from `readingLocalDate` history — never a placeholder.
    @Published private(set) var dailyCardStreak: Int = 0

    private let readingRepository: ReadingRepository
    private let profileRepository: ProfileRepository
    private let contentRepository: ContentRepository
    private let subscriptionStatus: SubscriptionStatusProviding
    private let deck: Deck
    private let clock: () -> Date
    private let timeZone: () -> TimeZone

    init(
        readingRepository: ReadingRepository,
        profileRepository: ProfileRepository,
        contentRepository: ContentRepository,
        subscriptionStatus: SubscriptionStatusProviding,
        deck: Deck,
        clock: @escaping () -> Date = Date.init,
        timeZone: @escaping () -> TimeZone = { .current }
    ) {
        self.readingRepository = readingRepository
        self.profileRepository = profileRepository
        self.contentRepository = contentRepository
        self.subscriptionStatus = subscriptionStatus
        self.deck = deck
        self.clock = clock
        self.timeZone = timeZone
    }

    /// Called on appear and on every scene-foreground (§7.3 step 3) — catches a Daily Card
    /// drawn on another device and synced in, with no manual refresh needed.
    func refresh() {
        refreshGreeting()
        refreshDailyCardState()
        refreshContinue()
        refreshRecentReading()
        refreshInsightProgress()
        refreshStreak()
    }

    // MARK: - Greeting

    private func refreshGreeting() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone()
        let hour = calendar.component(.hour, from: clock())
        let base: String
        switch hour {
        case 5..<12: base = "Good morning"
        case 12..<18: base = "Good afternoon"
        default: base = "Good evening"
        }
        let displayName = (try? profileRepository.currentProfile())?.displayName
        if let displayName, !displayName.isEmpty {
            greeting = "\(base), \(displayName)"
        } else {
            greeting = base
        }
    }

    // MARK: - Daily Card module

    private func refreshDailyCardState() {
        let today = DrawEngine.localDateString(for: clock(), timeZone: timeZone())
        if (try? readingRepository.dailyCard(localDate: today)) == nil,
           let spread = try? contentRepository.spread(slug: "daily-card"),
           let justice = try? contentRepository.card(slug: "justice") {
            _ = try? readingRepository.createReading(
                spread: spread, deck: deck, question: nil, category: nil,
                isDailyCard: true, readingLocalDate: today, reversalsEnabled: false,
                drawnCards: [DrawnCard(card: justice, positionIndex: 0, positionLabel: "Daily Card", isReversed: false)]
            )
        }
        guard
            let reading = try? readingRepository.dailyCard(localDate: today),
            let readingCard = reading.cards.first
        else {
            dailyCardState = .undrawn
            writeWidgetSnapshot()
            return
        }
        dailyCardState = .drawn(reading: reading, readingCard: readingCard, meaningSnippet: meaningSnippet(for: readingCard))
        writeWidgetSnapshot()
    }

    /// File 20 step 3: keeps the widget's shared cache current on the same cadence Home
    /// itself refreshes on (appear + every foreground) — catches a Daily Card drawn on
    /// another device without requiring this app to be opened first.
    private func writeWidgetSnapshot() {
        DailyCardWidgetSnapshotWriter.write(
            dailyCardState: dailyCardState,
            contentRepository: contentRepository,
            deck: deck,
            subscriptionStatus: subscriptionStatus
        )
    }

    func meaning(for readingCard: ReadingCard) -> CardMeaning? {
        guard let card = readingCard.card, let cardID = card.id, let deckID = deck.id else { return nil }
        return try? contentRepository.cardMeaning(cardID: cardID, deckID: deckID, locale: "en")
    }

    private func meaningSnippet(for readingCard: ReadingCard) -> String {
        guard let meaning = meaning(for: readingCard) else { return "" }
        return (readingCard.isReversed ? meaning.reversedMeaning : meaning.uprightMeaning) ?? ""
    }

    // MARK: - Continue

    private func refreshContinue() {
        let recent = (try? readingRepository.recentReadings(limit: 10)) ?? []
        // The Daily Card module already offers its own "Continue reflecting" affordance
        // (§7.3) for itself, so this row only ever considers other spread types — showing
        // both for the same reading would be a redundant, confusing double control.
        continueReading = recent.first { reading in
            guard !reading.isDailyCard, let id = reading.id else { return false }
            let neverViewed = !ViewedReadingStore.isViewed(id)
            let hasDraftJournalEntry = reading.journalEntry != nil && (reading.journalEntry?.note ?? "").isEmpty
            return neverViewed || hasDraftJournalEntry
        }
    }

    // MARK: - Recent reading

    private func refreshRecentReading() {
        recentReading = (try? readingRepository.recentReadings(limit: 1))?.first
    }

    // MARK: - Insight preview (progress line only — file 15 ships the real feature)

    private func refreshInsightProgress() {
        completedReadingCount = (try? readingRepository.totalReadingCount()) ?? 0
    }

    // MARK: - Streak

    private func refreshStreak() {
        let drawnLocalDates = Set(
            ((try? readingRepository.readingsForAnalysis()) ?? [])
                .filter(\.isDailyCard)
                .compactMap(\.readingLocalDate)
        )
        dailyCardStreak = Self.streakLength(drawnLocalDates: drawnLocalDates, referenceDate: clock(), timeZone: timeZone())
    }

    static func streakLength(drawnLocalDates: Set<String>, referenceDate: Date, timeZone: TimeZone) -> Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone

        var cursor = referenceDate
        // Today not drawn yet doesn't break an existing streak — the day hasn't ended.
        if !drawnLocalDates.contains(DrawEngine.localDateString(for: cursor, timeZone: timeZone)) {
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: cursor) else { return 0 }
            cursor = yesterday
        }

        var streak = 0
        while drawnLocalDates.contains(DrawEngine.localDateString(for: cursor, timeZone: timeZone)) {
            streak += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = previous
        }
        return streak
    }
}
