//
//  EntitlementGate.swift
//  Arcanora
//
//  §13.2's single source of truth for the free/premium capability matrix — every gating
//  check in the app calls into this file rather than scattering `isPremium()` reads
//  across features. Reading-flow checks (§9.4/§13.2's spread and AI limits) already had a
//  well-tested home in `ReadingFlowEntitlementGate` (file 05) — this composes that gate
//  rather than duplicating its logic, so there is still exactly one implementation of
//  each rule, just one more entry point in front of it.
//
//  Deliberately absent: any encyclopedia check. File 14's own scope explicitly forbids
//  calling into this type at all — full encyclopedia access is free on every tier, and
//  the absence of a `checkEncyclopedia...` method here is itself part of the enforcement
//  (there's nothing to accidentally wire up).
//

import Foundation

struct EntitlementGate {
    static let freeTierHistoryWindowDays = 30

    private let readingFlowGate: ReadingFlowEntitlementGate
    private let subscriptionStatus: SubscriptionStatusProviding
    private let now: () -> Date

    init(
        readingRepository: ReadingRepository,
        subscriptionStatus: SubscriptionStatusProviding,
        now: @escaping () -> Date = Date.init
    ) {
        self.readingFlowGate = ReadingFlowEntitlementGate(readingRepository: readingRepository, subscriptionStatus: subscriptionStatus, now: now)
        self.subscriptionStatus = subscriptionStatus
        self.now = now
    }

    // MARK: - Reading flow (§9.4, §13.2) — same implementation as file 05, one more door into it

    func checkSpreadAllowance(cardCount: Int, isDailyCard: Bool) throws -> ReadingAllowanceResult {
        try readingFlowGate.checkSpreadAllowance(cardCount: cardCount, isDailyCard: isDailyCard)
    }

    func checkAIInterpretationAllowance() throws -> ReadingAllowanceResult {
        try readingFlowGate.checkAIInterpretationAllowance()
    }

    func checkFollowUpAllowance(for reading: Reading) throws -> ReadingAllowanceResult {
        try readingFlowGate.checkFollowUpAllowance(for: reading)
    }

    // MARK: - Journal (file 13)

    /// §13.2: unlimited journal entries on every tier — always allowed. A named method
    /// exists so callers have one place to ask, even though the answer never varies.
    func checkJournalEntryAllowance() -> ReadingAllowanceResult { .allowed }

    /// §13.2's 30-day free-tier history/search visibility limit.
    func isJournalHistoryVisible(entryDate: Date) throws -> Bool {
        guard try !subscriptionStatus.isPremium() else { return true }
        let cutoff = Calendar.current.date(byAdding: .day, value: -Self.freeTierHistoryWindowDays, to: now()) ?? now()
        return entryDate >= cutoff
    }

    /// Premium feature — except during account deletion, where file 18 calls file 13's
    /// export generation function directly and must *not* route through this check at
    /// all (that bypass lives at file 18's call site, not here).
    func checkExportAllowance() throws -> ReadingAllowanceResult {
        try premiumOnly("Exporting your journal is a Premium feature.")
    }

    // MARK: - Not yet built (V1.1/V1.2) — gated now so the check exists the moment the feature ships

    func checkAdvancedSpreadAllowance() throws -> ReadingAllowanceResult {
        try premiumOnly("Custom spreads are a Premium feature.")
    }

    func checkAdditionalDeckAllowance() throws -> ReadingAllowanceResult {
        try premiumOnly("Additional decks are a Premium feature.")
    }

    func checkPatternInsightsAllowance() throws -> ReadingAllowanceResult {
        try premiumOnly("Pattern insights are a Premium feature.")
    }

    func checkMonthlyReflectionAllowance() throws -> ReadingAllowanceResult {
        try premiumOnly("Monthly reflection is a Premium feature.")
    }

    func checkWidgetAllowance() throws -> ReadingAllowanceResult {
        try premiumOnly("Widgets are a Premium feature.")
    }

    /// File 20 step 7: a product decision, not an architectural necessity — §13.2's table
    /// only names "Widgets" explicitly, but share-card export is gated identically. Gates
    /// the share *action* itself (the button/entry point), not just what the rendered
    /// image contains.
    func checkShareExportAllowance() throws -> ReadingAllowanceResult {
        try premiumOnly("Sharing a reading is a Premium feature.")
    }

    // MARK: - Cloud sync — capability check only, not wired to infrastructure (see below)

    /// §16.1 flags cloud sync as *possibly* a product-level gate even though CloudKit
    /// sync is architecturally free to the backend. This method exists so the capability
    /// matrix has a single place to ask the question, but nothing in `PersistenceController`
    /// (file 01) calls it: actually disabling CloudKit sync for free users would be a real
    /// behavior change to already-shipped infrastructure with data-safety implications,
    /// and the brief itself asks to "confirm this against file 01/16.1" rather than
    /// stating it as settled. Left callable-but-unenforced pending that product decision
    /// — flagged explicitly, not silently wired in either direction.
    func isCloudSyncEntitled() throws -> Bool {
        try subscriptionStatus.isPremium()
    }

    private func premiumOnly(_ message: String) throws -> ReadingAllowanceResult {
        try subscriptionStatus.isPremium() ? .allowed : .limitReached(message: message)
    }
}
