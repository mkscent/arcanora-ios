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
    /// Every attribute and to-one relationship is frozen the instant `completedAt` is set
    /// (§8.1, §11.2) — with three narrow, additive exceptions: file 12 (AI follow-up
    /// sheet) appends a clarification `ReadingCard` or attaches an `AIConversation`, and
    /// file 13 (Journal) attaches a `JournalEntry`. All three are relationship changes set
    /// from the *other* side (never a rewrite of anything already on `Reading` itself), so
    /// whitelisting the frozen keys here (rather than the allowed ones) means this check
    /// never has to reason about Core Data's less-reliable to-many change tracking — it
    /// only has to prove none of the keys it *does* reliably see changed.
    /// `ReadingCard.validateForUpdate()` separately guarantees "cards" can only ever grow,
    /// never mutate or shrink an existing entry.
    override public func validateForUpdate() throws {
        try super.validateForUpdate()
        guard !isInserted, completedAt != nil else { return }

        let frozenKeys: Set<String> = [
            "id", "sequenceNumber", "spreadNameSnapshot", "question", "category",
            "isDailyCard", "isSeededCard", "readingLocalDate", "reversalsEnabledSnapshot",
            "drawnAt", "completedAt", "createdAt", "modifiedAt", "spread", "deck",
        ]
        guard Set(changedValues().keys).isDisjoint(with: frozenKeys) else {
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
    /// True only for file 14's "Read with this card" — the card is chosen, not randomly
    /// drawn. File 15's frequency statistics must exclude these (§7.7) — a forced card is
    /// not evidence of what the shuffle actually produces.
    @NSManaged public var isSeededCard: Bool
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
