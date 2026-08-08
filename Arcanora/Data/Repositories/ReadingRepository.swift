//
//  ReadingRepository.swift
//  Arcanora
//
//  §8.1: draws are committed to the local store before the reveal completes, carrying a
//  client-generated UUID, a monotonic per-user sequence number, and a draw timestamp, and
//  written immutably. This repository exposes no update method for a `Reading` at all —
//  the only mutation path is `createReading`, and `Reading`/`ReadingCard`'s own
//  `validateForUpdate()` overrides reject any later attempt regardless.
//

import CoreData

struct DrawnCard {
    let card: Card
    let positionIndex: Int
    let positionLabel: String
    let isReversed: Bool
}

protocol ReadingRepository {
    @discardableResult
    func createReading(
        spread: Spread,
        deck: Deck,
        question: String?,
        category: String?,
        isDailyCard: Bool,
        readingLocalDate: String?,
        reversalsEnabled: Bool,
        drawnCards: [DrawnCard]
    ) throws -> Reading

    func reading(id: UUID) throws -> Reading?
    func dailyCard(localDate: String) throws -> Reading?
    /// The most recently drawn daily card, regardless of date — used to detect "already
    /// drawn" under a timezone change (§8.2), where the live device date can briefly
    /// disagree with the date the draw actually anchored to.
    func latestDailyCard() throws -> Reading?
    func recentReadings(limit: Int) throws -> [Reading]
    func nextSequenceNumber() throws -> Int64
    /// Every reading, regardless of type — backs Home's insight-preview progress line
    /// (§7.3: "Patterns appear after 10 readings — you have {n}"), not the insight engine
    /// itself (file 15).
    func totalReadingCount() throws -> Int

    /// Supports the free-tier weekly spread allowance check (§13.2) — the trigger point
    /// lives in file 05; file 16 owns the subscription/paywall system itself.
    func readingCount(cardCount: Int, isDailyCard: Bool, drawnOnOrAfter: Date?) throws -> Int
    /// Supports the free-tier AI interpretation allowance check (§9.4): 3 lifetime, then 1
    /// per week. Pass `nil` for the lifetime count, a week-ago `Date` for the weekly one.
    func aiInterpretationCount(drawnOnOrAfter: Date?) throws -> Int
}

final class CoreDataReadingRepository: ReadingRepository {
    private let context: NSManagedObjectContext

    init(context: NSManagedObjectContext) {
        self.context = context
    }

    /// Fetch-then-increment is safe here because every repository in this app operates on
    /// `viewContext`, which is only ever touched from the MainActor (project-wide default
    /// isolation) — there is no second thread that could interleave between this fetch and
    /// `createReading`'s save. A background-context writer would need its own locking.
    func nextSequenceNumber() throws -> Int64 {
        let request = Reading.fetchRequest()
        request.sortDescriptors = [NSSortDescriptor(key: "sequenceNumber", ascending: false)]
        request.fetchLimit = 1
        let last = try context.fetch(request).first
        return (last?.sequenceNumber ?? 0) + 1
    }

    @discardableResult
    func createReading(
        spread: Spread,
        deck: Deck,
        question: String?,
        category: String?,
        isDailyCard: Bool,
        readingLocalDate: String?,
        reversalsEnabled: Bool,
        drawnCards: [DrawnCard]
    ) throws -> Reading {
        let now = Date()

        let reading = Reading(context: context)
        reading.id = UUID()
        reading.sequenceNumber = try nextSequenceNumber()
        reading.spread = spread
        reading.spreadNameSnapshot = spread.name
        reading.deck = deck
        reading.question = question
        reading.category = category
        reading.isDailyCard = isDailyCard
        reading.readingLocalDate = readingLocalDate
        reading.reversalsEnabledSnapshot = reversalsEnabled
        reading.drawnAt = now
        reading.createdAt = now
        reading.modifiedAt = now
        // Completion is the draw itself, not a later step — set in the same transaction so
        // the record is immutable from the moment it exists (§8.1).
        reading.completedAt = now

        for drawn in drawnCards {
            let readingCard = ReadingCard(context: context)
            readingCard.id = UUID()
            readingCard.reading = reading
            readingCard.card = drawn.card
            readingCard.positionIndex = Int32(drawn.positionIndex)
            readingCard.positionLabel = drawn.positionLabel
            readingCard.isReversed = drawn.isReversed
            readingCard.drawnAt = now
            readingCard.createdAt = now
            readingCard.modifiedAt = now
        }

        try context.save()
        return reading
    }

    func reading(id: UUID) throws -> Reading? {
        let request = Reading.fetchRequest()
        request.predicate = NSPredicate(format: "id == %@", id as CVarArg)
        request.fetchLimit = 1
        return try context.fetch(request).first
    }

    func dailyCard(localDate: String) throws -> Reading? {
        let request = Reading.fetchRequest()
        request.predicate = NSPredicate(format: "isDailyCard == YES AND readingLocalDate == %@", localDate)
        request.fetchLimit = 1
        return try context.fetch(request).first
    }

    func latestDailyCard() throws -> Reading? {
        let request = Reading.fetchRequest()
        request.predicate = NSPredicate(format: "isDailyCard == YES")
        request.sortDescriptors = [NSSortDescriptor(key: "readingLocalDate", ascending: false)]
        request.fetchLimit = 1
        return try context.fetch(request).first
    }

    func recentReadings(limit: Int) throws -> [Reading] {
        let request = Reading.fetchRequest()
        request.sortDescriptors = [NSSortDescriptor(key: "sequenceNumber", ascending: false)]
        request.fetchLimit = limit
        return try context.fetch(request)
    }

    func totalReadingCount() throws -> Int {
        try context.count(for: Reading.fetchRequest())
    }

    func readingCount(cardCount: Int, isDailyCard: Bool, drawnOnOrAfter: Date?) throws -> Int {
        let request = Reading.fetchRequest()
        var predicates = [
            NSPredicate(format: "isDailyCard == %@", NSNumber(value: isDailyCard)),
            NSPredicate(format: "cards.@count == %d", cardCount),
        ]
        if let drawnOnOrAfter {
            predicates.append(NSPredicate(format: "drawnAt >= %@", drawnOnOrAfter as NSDate))
        }
        request.predicate = NSCompoundPredicate(andPredicateWithSubpredicates: predicates)
        return try context.count(for: request)
    }

    func aiInterpretationCount(drawnOnOrAfter: Date?) throws -> Int {
        let request = Reading.fetchRequest()
        var predicates = [NSPredicate(format: "aiConversation != nil")]
        if let drawnOnOrAfter {
            predicates.append(NSPredicate(format: "drawnAt >= %@", drawnOnOrAfter as NSDate))
        }
        request.predicate = NSCompoundPredicate(andPredicateWithSubpredicates: predicates)
        return try context.count(for: request)
    }
}
