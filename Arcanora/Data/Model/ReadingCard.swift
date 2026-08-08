//
//  ReadingCard.swift
//  Arcanora
//
//  Manually written for the same reason as `Reading.swift`: denormalizes orientation and
//  position at draw time (§11.2) and is never legitimately updated after creation — later
//  changes to a spread definition or preferences must never alter recorded history.
//

import CoreData

@objc(ReadingCard)
public final class ReadingCard: NSManagedObject {
    override public func validateForUpdate() throws {
        try super.validateForUpdate()
        if !isInserted {
            throw RepositoryError.immutable(entity: "ReadingCard")
        }
    }
}

extension ReadingCard {
    @NSManaged public var id: UUID?
    @NSManaged public var positionIndex: Int32
    /// Denormalized from `SpreadPosition.label` at draw time — never a live reference.
    @NSManaged public var positionLabel: String?
    @NSManaged public var isReversed: Bool
    /// Set once at creation, never after (§7.5) — a card drawn mid-conversation via the
    /// AI follow-up sheet's clarification-card flow, permanently distinguished from the
    /// original draw wherever the reading is displayed.
    @NSManaged public var isClarification: Bool
    @NSManaged public var drawnAt: Date?
    @NSManaged public var createdAt: Date?
    @NSManaged public var modifiedAt: Date?

    @NSManaged public var reading: Reading?
    @NSManaged public var card: Card?
}

extension ReadingCard: Identifiable {}
