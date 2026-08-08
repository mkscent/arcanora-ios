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
    func entries(includeArchived: Bool, includeDeleted: Bool) throws -> [JournalEntry]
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
}
