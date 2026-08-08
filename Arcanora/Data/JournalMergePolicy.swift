//
//  JournalMergePolicy.swift
//  Arcanora
//
//  §16.4: the default last-writer-wins merge is not acceptable for journal note text —
//  losing an entry to a silent merge is an unrecoverable trust failure. On a detected
//  conflict, both versions are retained with a timestamped divider. Every other mutable
//  field (tags, mood, favourite/archive flags, preferences) keeps Core Data's ordinary
//  store-wins behavior, since only note text carries a no-data-loss requirement.
//

import CoreData

final class JournalMergePolicy: NSMergePolicy {
    init() {
        super.init(merge: .mergeByPropertyStoreTrumpMergePolicyType)
    }

    override func resolve(optimisticLockingConflicts list: [NSMergeConflict]) throws {
        // Capture the note conflicts before the default resolution runs, since it would
        // otherwise resolve `note` the same store-wins way as every other property.
        var noteConflicts: [(entry: JournalEntry, local: String, remote: String)] = []
        for conflict in list {
            guard
                let entry = conflict.sourceObject as? JournalEntry,
                let persisted = conflict.persistedSnapshot,
                let remoteNote = persisted["note"] as? String,
                let localNote = entry.note,
                localNote != remoteNote
            else {
                continue
            }
            noteConflicts.append((entry, localNote, remoteNote))
        }

        // Let the base store-wins policy resolve every property on every conflict first —
        // it is the correct, well-tested behavior for tags, mood, favourite/archive flags
        // and preferences (§16.4). This also sets `note` to the store's value, which the
        // loop below then overrides for the entries that actually had a note conflict.
        try super.resolve(optimisticLockingConflicts: list)

        for (entry, local, remote) in noteConflicts {
            entry.note = Self.mergedNote(local: local, remote: remote)
        }
    }

    static func mergedNote(local: String, remote: String) -> String {
        let divider = "\n\n— both versions kept, merged \(dividerFormatter.string(from: Date())) —\n\n"
        return remote + divider + local
    }

    private static let dividerFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()
}
