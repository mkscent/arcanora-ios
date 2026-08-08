//
//  DeletionService.swift
//  Arcanora
//
//  §11.1/§21.3: deleting a single entry marks it immediately (the UI confirms right away)
//  but only *purges* it from primary storage within a 24h grace window — those are two
//  different moments, deliberately not conflated (step 10). "Delete all journal content"
//  is a separate, stronger action: immediate, unconditional, no grace period, because the
//  user has already confirmed that intent explicitly (matches the UX file 18's
//  account-deletion flow needs — this type is designed to be shared with it, per the
//  brief's own coordination note, even though file 18 doesn't exist yet).
//

import Foundation

protocol DeletionService {
    /// Soft-deletes now (confirmed to the user immediately); the entry becomes eligible
    /// for the next purge sweep once `PurgeGracePeriod` has elapsed, not before.
    func deleteEntry(id: UUID) throws

    /// Hard-deletes every entry whose `deletedAt` is at least `PurgeGracePeriod` old as of
    /// `now`. Returns the count purged. Call this on app launch (and/or whenever the
    /// Journal tab opens) — there is no background task infrastructure in this app to run
    /// it while the app isn't running, so "within 24 hours" is honored on a best-effort
    /// basis bounded by how often the app is opened, which is the same honesty tradeoff
    /// the backup-purge copy (§13's "stated honestly, not enforced by this app") already
    /// makes for Apple's own backup timeline.
    @discardableResult
    func purgeExpiredJournalEntries(now: Date) throws -> Int

    /// Immediate, unconditional — the explicit "delete all journal content" action.
    func deleteAllJournalContent() throws
}

final class JournalDeletionService: DeletionService {
    static let purgeGracePeriod: TimeInterval = 24 * 60 * 60

    private let journalRepository: JournalRepository

    init(journalRepository: JournalRepository) {
        self.journalRepository = journalRepository
    }

    func deleteEntry(id: UUID) throws {
        try journalRepository.softDelete(entryID: id)
    }

    @discardableResult
    func purgeExpiredJournalEntries(now: Date = Date()) throws -> Int {
        let cutoff = now.addingTimeInterval(-Self.purgeGracePeriod)
        return try journalRepository.purgeSoftDeletedEntries(deletedOnOrBefore: cutoff)
    }

    func deleteAllJournalContent() throws {
        try journalRepository.deleteAllEntries()
    }
}
