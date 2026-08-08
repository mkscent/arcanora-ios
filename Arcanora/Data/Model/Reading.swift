//
//  Reading.swift
//  Arcanora
//
//  Manually written (not Xcode-codegen'd) so immutability can be enforced at the model
//  layer: `Reading` is immutable after completion (§8.1, §11.2) — corrections create a new
//  record, nothing rewrites a draw. `completedAt` is set once, at creation, by
//  `ReadingRepository`; any later attempt to change an already-completed Reading fails the
//  save.
//

import CoreData

@objc(Reading)
public final class Reading: NSManagedObject {
    override public func validateForUpdate() throws {
        try super.validateForUpdate()
        if !isInserted, completedAt != nil {
            throw RepositoryError.immutable(entity: "Reading")
        }
    }
}

extension Reading {
    @NSManaged public var id: UUID?
    @NSManaged public var sequenceNumber: Int64
    @NSManaged public var spreadNameSnapshot: String?
    @NSManaged public var question: String?
    @NSManaged public var category: String?
    @NSManaged public var isDailyCard: Bool
    /// Anchors Daily Card determinism to the user's local calendar day at draw time
    /// (`yyyy-MM-dd`) — §8.2. Only set when `isDailyCard` is true.
    @NSManaged public var readingLocalDate: String?
    @NSManaged public var reversalsEnabledSnapshot: Bool
    @NSManaged public var drawnAt: Date?
    @NSManaged public var completedAt: Date?
    @NSManaged public var createdAt: Date?
    @NSManaged public var modifiedAt: Date?

    @NSManaged public var spread: Spread?
    @NSManaged public var deck: Deck?
    @NSManaged public var cards: Set<ReadingCard>
    @NSManaged public var journalEntry: JournalEntry?
    @NSManaged public var aiConversation: AIConversation?
}

extension Reading: Identifiable {}
