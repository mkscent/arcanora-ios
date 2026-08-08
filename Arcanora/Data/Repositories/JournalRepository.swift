//
//  JournalRepository.swift
//  Arcanora
//
//  §11.1: create, edit, search, filter, tag, favourite, archive, delete. Delete is real —
//  `softDelete` marks the entry so it stops appearing in reads immediately; the actual
//  24-hour primary-storage / 30-day backup purge sweep is a later file's concern, but the
//  timestamp this repository writes is what that sweep will key on.
//

import CoreData

/// Filter/search inputs for file 13 step 5. `query` matches notes, the reading's question,
/// any drawn card's name, and any tag's label — all four, always, per the acceptance
/// criterion ("results cover notes, questions, card names, and tags"). Every other field
/// narrows further; `nil`/`false` means "don't filter on this."
struct JournalSearchFilter {
    var query: String?
    var dateRange: ClosedRange<Date>?
    var cardID: UUID?
    var spreadID: UUID?
    var moodID: UUID?
    var favouritesOnly: Bool = false
    var includeArchived: Bool = false

    static let none = JournalSearchFilter()
}

protocol JournalRepository {
    @discardableResult
    func createEntry(reading: Reading?, note: String?, mood: Mood?, tags: [Tag]) throws -> JournalEntry

    func updateNote(entryID: UUID, note: String) throws
    func setFavourite(entryID: UUID, isFavourite: Bool) throws
    func setArchived(entryID: UUID, isArchived: Bool) throws
    func setMood(entryID: UUID, mood: Mood?) throws
    func setTags(entryID: UUID, tags: [Tag]) throws
    func softDelete(entryID: UUID) throws

    func entry(id: UUID) throws -> JournalEntry?
    func entry(forReadingID readingID: UUID) throws -> JournalEntry?
    func entries(includeArchived: Bool, includeDeleted: Bool) throws -> [JournalEntry]

    /// Never date-filters at the query level for tier reasons — the free-tier 30-day
    /// visibility limit (step 8) is presentation-layer gating (still-visible-but-locked
    /// rows), not a data-layer exclusion, so this always returns every match regardless of
    /// subscription tier. `dateRange` in `filter` is the user's own explicit date filter,
    /// unrelated to that tier limit.
    func searchEntries(_ filter: JournalSearchFilter) throws -> [JournalEntry]

    /// Backs the "purged within 24h" acceptance criterion (step 10) — a hard delete of
    /// every `JournalEntry` whose `deletedAt` is at or before `cutoff`. Returns the count
    /// purged so callers/tests can assert on it without a second fetch.
    @discardableResult
    func purgeSoftDeletedEntries(deletedOnOrBefore cutoff: Date) throws -> Int

    /// Immediate, unconditional hard delete of every entry — the explicit "delete all
    /// journal content" action (step 10), not the 24h-graced single-entry path.
    func deleteAllEntries() throws

    /// Lazily seeds a small curated set on first call (mirrors how
    /// `CoreDataPreferencesRepository.currentPreferences()` lazily creates its singleton)
    /// — nothing else in the app seeds `Mood` content today.
    func availableMoods() throws -> [Mood]
    /// Curated tag suggestions only (`Tag.isCurated == true`) — distinct from
    /// `findOrCreateTag`, which is how a user's own free-form tag gets created.
    func availableTags() throws -> [Tag]
    @discardableResult
    func findOrCreateTag(label: String) throws -> Tag
}

final class CoreDataJournalRepository: JournalRepository {
    private let context: NSManagedObjectContext

    init(context: NSManagedObjectContext) {
        self.context = context
    }

    @discardableResult
    func createEntry(reading: Reading?, note: String?, mood: Mood?, tags: [Tag]) throws -> JournalEntry {
        let now = Date()
        let entry = JournalEntry(context: context)
        entry.id = UUID()
        entry.reading = reading
        entry.note = note
        entry.mood = mood
        entry.tags = NSSet(array: tags)
        entry.isFavourite = false
        entry.isArchived = false
        entry.createdAt = now
        entry.modifiedAt = now
        try context.save()
        return entry
    }

    func updateNote(entryID: UUID, note: String) throws {
        guard let entry = try entry(id: entryID) else { throw RepositoryError.notFound }
        entry.note = note
        entry.modifiedAt = Date()
        try context.save()
    }

    func setFavourite(entryID: UUID, isFavourite: Bool) throws {
        guard let entry = try entry(id: entryID) else { throw RepositoryError.notFound }
        entry.isFavourite = isFavourite
        entry.modifiedAt = Date()
        try context.save()
    }

    func setArchived(entryID: UUID, isArchived: Bool) throws {
        guard let entry = try entry(id: entryID) else { throw RepositoryError.notFound }
        entry.isArchived = isArchived
        entry.modifiedAt = Date()
        try context.save()
    }

    func setMood(entryID: UUID, mood: Mood?) throws {
        guard let entry = try entry(id: entryID) else { throw RepositoryError.notFound }
        entry.mood = mood
        entry.modifiedAt = Date()
        try context.save()
    }

    func setTags(entryID: UUID, tags: [Tag]) throws {
        guard let entry = try entry(id: entryID) else { throw RepositoryError.notFound }
        entry.tags = NSSet(array: tags)
        entry.modifiedAt = Date()
        try context.save()
    }

    func softDelete(entryID: UUID) throws {
        guard let entry = try entry(id: entryID) else { throw RepositoryError.notFound }
        entry.deletedAt = Date()
        entry.modifiedAt = Date()
        try context.save()
    }

    func entry(id: UUID) throws -> JournalEntry? {
        let request = JournalEntry.fetchRequest()
        request.predicate = NSPredicate(format: "id == %@", id as CVarArg)
        request.fetchLimit = 1
        return try context.fetch(request).first
    }

    func entry(forReadingID readingID: UUID) throws -> JournalEntry? {
        let request = JournalEntry.fetchRequest()
        request.predicate = NSPredicate(format: "reading.id == %@", readingID as CVarArg)
        request.fetchLimit = 1
        return try context.fetch(request).first
    }

    func entries(includeArchived: Bool, includeDeleted: Bool) throws -> [JournalEntry] {
        let request = JournalEntry.fetchRequest()
        var predicates: [NSPredicate] = []
        if !includeArchived {
            predicates.append(NSPredicate(format: "isArchived == NO"))
        }
        if !includeDeleted {
            predicates.append(NSPredicate(format: "deletedAt == nil"))
        }
        if !predicates.isEmpty {
            request.predicate = NSCompoundPredicate(andPredicateWithSubpredicates: predicates)
        }
        request.sortDescriptors = [NSSortDescriptor(key: "createdAt", ascending: false)]
        return try context.fetch(request)
    }

    func searchEntries(_ filter: JournalSearchFilter) throws -> [JournalEntry] {
        let request = JournalEntry.fetchRequest()
        var predicates: [NSPredicate] = [NSPredicate(format: "deletedAt == nil")]

        if !filter.includeArchived {
            predicates.append(NSPredicate(format: "isArchived == NO"))
        }
        if let query = filter.query?.trimmingCharacters(in: .whitespacesAndNewlines), !query.isEmpty {
            predicates.append(NSCompoundPredicate(orPredicateWithSubpredicates: [
                NSPredicate(format: "note CONTAINS[cd] %@", query),
                NSPredicate(format: "reading.question CONTAINS[cd] %@", query),
                NSPredicate(format: "ANY reading.cards.card.name CONTAINS[cd] %@", query),
                NSPredicate(format: "ANY tags.label CONTAINS[cd] %@", query),
            ]))
        }
        if let dateRange = filter.dateRange {
            predicates.append(NSPredicate(format: "createdAt >= %@ AND createdAt <= %@", dateRange.lowerBound as NSDate, dateRange.upperBound as NSDate))
        }
        if let cardID = filter.cardID {
            predicates.append(NSPredicate(format: "ANY reading.cards.card.id == %@", cardID as CVarArg))
        }
        if let spreadID = filter.spreadID {
            predicates.append(NSPredicate(format: "reading.spread.id == %@", spreadID as CVarArg))
        }
        if let moodID = filter.moodID {
            predicates.append(NSPredicate(format: "mood.id == %@", moodID as CVarArg))
        }
        if filter.favouritesOnly {
            predicates.append(NSPredicate(format: "isFavourite == YES"))
        }

        request.predicate = NSCompoundPredicate(andPredicateWithSubpredicates: predicates)
        request.sortDescriptors = [NSSortDescriptor(key: "createdAt", ascending: false)]
        return try context.fetch(request)
    }

    @discardableResult
    func purgeSoftDeletedEntries(deletedOnOrBefore cutoff: Date) throws -> Int {
        let request = JournalEntry.fetchRequest()
        request.predicate = NSPredicate(format: "deletedAt != nil AND deletedAt <= %@", cutoff as NSDate)
        let expired = try context.fetch(request)
        guard !expired.isEmpty else { return 0 }
        expired.forEach(context.delete)
        try context.save()
        return expired.count
    }

    func deleteAllEntries() throws {
        let request = JournalEntry.fetchRequest()
        let all = try context.fetch(request)
        guard !all.isEmpty else { return }
        all.forEach(context.delete)
        try context.save()
    }

    // MARK: - Moods / tags

    private static let curatedMoodLabels = [
        "Peaceful", "Hopeful", "Anxious", "Curious", "Grateful", "Uncertain", "Reflective", "Restless",
    ]

    func availableMoods() throws -> [Mood] {
        let request = Mood.fetchRequest()
        request.sortDescriptors = [NSSortDescriptor(key: "sortOrder", ascending: true)]
        let existing = try context.fetch(request)
        guard existing.isEmpty else { return existing }

        let now = Date()
        let created = Self.curatedMoodLabels.enumerated().map { index, label -> Mood in
            let mood = Mood(context: context)
            mood.id = UUID()
            mood.label = label
            mood.sortOrder = Int32(index)
            mood.createdAt = now
            mood.modifiedAt = now
            return mood
        }
        try context.save()
        return created
    }

    func availableTags() throws -> [Tag] {
        let request = Tag.fetchRequest()
        request.predicate = NSPredicate(format: "isCurated == YES")
        request.sortDescriptors = [NSSortDescriptor(key: "label", ascending: true)]
        return try context.fetch(request)
    }

    @discardableResult
    func findOrCreateTag(label: String) throws -> Tag {
        let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
        let request = Tag.fetchRequest()
        request.predicate = NSPredicate(format: "label ==[cd] %@", trimmed)
        request.fetchLimit = 1
        if let existing = try context.fetch(request).first {
            return existing
        }
        let now = Date()
        let tag = Tag(context: context)
        tag.id = UUID()
        tag.label = trimmed
        tag.isCurated = false
        tag.createdAt = now
        tag.modifiedAt = now
        try context.save()
        return tag
    }
}
