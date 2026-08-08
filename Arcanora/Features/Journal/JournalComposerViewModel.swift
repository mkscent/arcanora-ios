//
//  JournalComposerViewModel.swift
//  Arcanora
//
//  §7.6 step 2/3: the reflection question renders as context above the note field, never
//  pre-filled inside it — `initialNote` exists only so a future caller *could* seed genuine
//  draft text (none does today; the note starts empty). Save is optimistic (step 3): the
//  Core Data write is local and synchronous, so returning from `save()` is itself the
//  signal to dismiss — there is no network wait anywhere in this path.
//

import Combine
import Foundation

@MainActor
final class JournalComposerViewModel: ObservableObject {
    @Published var note: String
    @Published var selectedMoodLabel: String?
    @Published var selectedTagLabels: Set<String> = []
    @Published var tagInput: String = ""

    let reflectionQuestion: String?
    let availableMoodLabels: [String]
    let suggestedTagLabels: [String]

    private let reading: Reading?
    private let journalRepository: JournalRepository
    private let moods: [Mood]

    init(
        reading: Reading?,
        reflectionQuestion: String?,
        initialNote: String = "",
        journalRepository: JournalRepository,
        moods: [Mood],
        curatedTags: [Tag]
    ) {
        self.reading = reading
        self.reflectionQuestion = reflectionQuestion
        self.note = initialNote
        self.journalRepository = journalRepository
        self.moods = moods
        self.availableMoodLabels = moods.compactMap(\.label)
        self.suggestedTagLabels = curatedTags.compactMap(\.label)
    }

    func addTypedTag() {
        let trimmed = tagInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        selectedTagLabels.insert(trimmed)
        tagInput = ""
    }

    func toggleTag(_ label: String) {
        if selectedTagLabels.contains(label) {
            selectedTagLabels.remove(label)
        } else {
            selectedTagLabels.insert(label)
        }
    }

    /// Returns the saved entry, or `nil` if the local write itself failed (never blocks on
    /// anything else — CloudKit sync happens after this returns, entirely in the
    /// background, per §16.4/step 3).
    @discardableResult
    func save() -> JournalEntry? {
        let mood = moods.first { $0.label == selectedMoodLabel }
        let tags = selectedTagLabels.compactMap { try? journalRepository.findOrCreateTag(label: $0) }
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)

        return try? journalRepository.createEntry(
            reading: reading,
            note: trimmedNote.isEmpty ? nil : trimmedNote,
            mood: mood,
            tags: tags
        )
    }
}
