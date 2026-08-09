//
//  NotificationMiscTests.swift
//  ArcanoraTests
//
//  Covers implementation file 17's remaining pieces: the literal "no code path exists
//  that could send a streak notification" requirement (verified by searching the actual
//  source files, not just trusting the absence of a `.streak` enum case), the 14-day
//  permission re-ask cooldown, the "draws but rarely journals" signal, and
//  `PreferencesRepository.markNotificationSent`.
//

import CoreData
import XCTest
@testable import Arcanora

final class NotificationMiscTests: XCTestCase {
    // MARK: - Streak absence (§6.12 — "no code path... ever," a literal search, not a convention)

    func testNoNotificationSourceFileMentionsStreaks() throws {
        let thisFile = URL(fileURLWithPath: #filePath)
        // ArcanoraTests/NotificationMiscTests.swift -> repo root -> Arcanora/Notifications
        let repoRoot = thisFile.deletingLastPathComponent().deletingLastPathComponent()
        let notificationsDirectory = repoRoot.appendingPathComponent("Arcanora/Notifications")

        let files = try FileManager.default.contentsOfDirectory(at: notificationsDirectory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }
        XCTAssertFalse(files.isEmpty, "sanity check: the notifications directory must actually be found and non-empty for this search to mean anything")

        for file in files {
            let contents = try String(contentsOf: file, encoding: .utf8)
            // Strip `//` comments first — this file's own doc comments legitimately
            // *explain* the deliberate absence of a streak case (documenting a decision
            // is not a code path), so the search below must look at code only, matching
            // the acceptance criterion's literal "code path" wording.
            let codeOnly = contents
                .split(separator: "\n")
                .map { line -> Substring in
                    if let commentRange = line.range(of: "//") {
                        return line[line.startIndex..<commentRange.lowerBound]
                    }
                    return line
                }
                .joined(separator: "\n")

            XCTAssertFalse(
                codeOnly.lowercased().contains("streak"),
                "\(file.lastPathComponent) contains a real code reference to streaks, not just a comment — per §6.12, streaks display in Profile only, never in a notification"
            )
        }
    }

    func testNotificationCategoryHasNoStreakCase() {
        XCTAssertFalse(NotificationCategory.allCases.map(\.rawValue).contains { $0.lowercased().contains("streak") })
    }

    // MARK: - Permission re-ask policy (step 2)

    func testCannotReAskBeforeEverAsking() {
        XCTAssertFalse(NotificationPermissionReAskPolicy.canReAsk(lastRequestedAt: nil, now: Date()))
    }

    func testCannotReAskWithinFourteenDays() {
        let now = Date()
        let requestedThirteenDaysAgo = now.addingTimeInterval(-13 * 24 * 60 * 60)
        XCTAssertFalse(NotificationPermissionReAskPolicy.canReAsk(lastRequestedAt: requestedThirteenDaysAgo, now: now))
    }

    func testCanReAskAfterFourteenDays() {
        let now = Date()
        let requestedFifteenDaysAgo = now.addingTimeInterval(-15 * 24 * 60 * 60)
        XCTAssertTrue(NotificationPermissionReAskPolicy.canReAsk(lastRequestedAt: requestedFifteenDaysAgo, now: now))
    }

    // MARK: - Journal engagement signal ("draws but rarely journals")

    @MainActor
    func testDrawsButRarelyJournalsRequiresAMinimumSampleAndALowRatio() throws {
        let controller = PersistenceController.inMemory
        let context = controller.container.viewContext
        UserDefaults.standard.removeObject(forKey: "arcanora.content.loadedContentVersion")
        try ContentLoader(context: context).loadBundledContentIfNeeded()

        let contentRepository = CoreDataContentRepository(context: context)
        let readingRepository = CoreDataReadingRepository(context: context)
        let journalRepository = CoreDataJournalRepository(context: context)
        let signal = CoreDataJournalEngagementSignalProvider(readingRepository: readingRepository, journalRepository: journalRepository)

        let deck = try XCTUnwrap(try contentRepository.defaultDeck())
        let spread = try XCTUnwrap(try contentRepository.spread(slug: "one-card"))
        let cardRequest = Card.fetchRequest()
        cardRequest.predicate = NSPredicate(format: "slug == %@", "the-fool")
        cardRequest.fetchLimit = 1
        let card = try XCTUnwrap(context.fetch(cardRequest).first)

        let now = Date()

        // Below the minimum sample — must not fire even with zero journal entries.
        for _ in 0..<3 {
            try readingRepository.createReading(
                spread: spread, deck: deck, question: nil, category: nil, isDailyCard: false,
                readingLocalDate: nil, reversalsEnabled: true,
                drawnCards: [DrawnCard(card: card, positionIndex: 0, positionLabel: "Your question", isReversed: false)]
            )
        }
        XCTAssertFalse(try signal.drawsButRarelyJournals(now: now))

        // Now clear the minimum-sample bar with zero journal entries — must fire.
        for _ in 0..<5 {
            try readingRepository.createReading(
                spread: spread, deck: deck, question: nil, category: nil, isDailyCard: false,
                readingLocalDate: nil, reversalsEnabled: true,
                drawnCards: [DrawnCard(card: card, positionIndex: 0, positionLabel: "Your question", isReversed: false)]
            )
        }
        XCTAssertTrue(try signal.drawsButRarelyJournals(now: now))

        // Journal almost every reading — must no longer fire.
        for _ in 0..<7 {
            try journalRepository.createEntry(reading: nil, note: "A note.", mood: nil, tags: [])
        }
        XCTAssertFalse(try signal.drawsButRarelyJournals(now: now))
    }

    // MARK: - PreferencesRepository.markNotificationSent

    @MainActor
    func testMarkNotificationSentWritesLastSentAt() throws {
        let controller = PersistenceController.inMemory
        let context = controller.container.viewContext
        let userRepository = CoreDataUserRepository(context: context)
        let preferencesRepository = CoreDataPreferencesRepository(context: context, userRepository: userRepository)

        try preferencesRepository.setNotificationPreference(category: "lifecycle", isEnabled: true, timeOfDay: nil)
        let now = Date()
        try preferencesRepository.markNotificationSent(category: "lifecycle", at: now)

        let preference = try preferencesRepository.notificationPreferences().first { $0.category == "lifecycle" }
        XCTAssertEqual(preference?.lastSentAt, now)
    }

    @MainActor
    func testMarkNotificationSentIsANoOpForAnUnknownCategory() throws {
        let controller = PersistenceController.inMemory
        let context = controller.container.viewContext
        let userRepository = CoreDataUserRepository(context: context)
        let preferencesRepository = CoreDataPreferencesRepository(context: context, userRepository: userRepository)

        // Must not throw or create a stray record.
        try preferencesRepository.markNotificationSent(category: "doesNotExist", at: Date())
        XCTAssertTrue(try preferencesRepository.notificationPreferences().isEmpty)
    }
}
