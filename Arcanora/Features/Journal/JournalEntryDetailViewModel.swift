//
//  JournalEntryDetailViewModel.swift
//  Arcanora
//
//  §7.6 step 4: the full reading (cards, positions, question, interpretation, conversation
//  transcript including clarification cards from file 12) with the note editable in place.
//  Built from a `Reading`, not a `JournalEntry` — a reading may not have been saved to
//  journal yet (Home's "Recent reading" row reaches this view too), so `hasEntry` is a
//  real, checked state, not an assumption.
//

import Combine
import CoreData
import Foundation

struct ConversationTurn: Identifiable, Equatable {
    let id: UUID
    let role: AIMessageRole
    let content: String
}

@MainActor
final class JournalEntryDetailViewModel: ObservableObject {
    @Published private(set) var entry: JournalEntry?
    @Published var note: String = ""
    @Published private(set) var isFavourite: Bool = false
    @Published private(set) var readingCards: [ReadingCard] = []
    @Published private(set) var moodLabel: String?
    @Published private(set) var tagLabels: [String] = []
    @Published private(set) var interpretationText: String?
    @Published private(set) var conversationTurns: [ConversationTurn] = []

    let reading: Reading
    var hasEntry: Bool { entry != nil }
    var question: String? { reading.question }
    var spreadName: String? { reading.spreadNameSnapshot }

    private let journalRepository: JournalRepository
    private let contentRepository: ContentRepository

    init(reading: Reading, journalRepository: JournalRepository, contentRepository: ContentRepository) {
        self.reading = reading
        self.journalRepository = journalRepository
        self.contentRepository = contentRepository
        load()
    }

    /// §6.11/file 19: the P0 artwork description for VoiceOver, following the same
    /// fetch-by-locale pattern as `ReadingFlowViewModel.meaning(for:)`.
    func meaning(for readingCard: ReadingCard) -> CardMeaning? {
        guard let card = readingCard.card, let cardID = card.id, let deckID = reading.deck?.id else { return nil }
        return try? contentRepository.cardMeaning(cardID: cardID, deckID: deckID, locale: "en")
    }

    func load() {
        entry = reading.id.flatMap { try? journalRepository.entry(forReadingID: $0) }
        note = entry?.note ?? ""
        isFavourite = entry?.isFavourite ?? false
        moodLabel = entry?.mood?.label
        tagLabels = ((entry?.tags as? Set<Tag>) ?? []).compactMap(\.label).sorted()

        readingCards = reading.cards.sorted { $0.positionIndex < $1.positionIndex }

        let messages = Self.sortedMessages(reading.aiConversation)
        // Message 1 is the interpretation already shown on the reading screen (file 08/12)
        // — rendered here as its own section, not folded into the transcript below it.
        interpretationText = messages.first?.content
        conversationTurns = messages.dropFirst().map {
            ConversationTurn(
                id: $0.id ?? UUID(),
                role: $0.role.flatMap(AIMessageRole.init(rawValue:)) ?? .assistant,
                content: $0.content ?? ""
            )
        }
    }

    /// Creates the entry lazily — the path for a reading that reached this view (e.g. via
    /// Home's "Recent reading" row) without ever going through the composer.
    func createEntryIfNeeded(journalRepository: JournalRepository) {
        guard entry == nil else { return }
        entry = try? journalRepository.createEntry(reading: reading, note: nil, mood: nil, tags: [])
        load()
    }

    func saveNote() {
        guard let entryID = entry?.id else { return }
        try? journalRepository.updateNote(entryID: entryID, note: note)
        load()
    }

    func toggleFavourite() {
        guard let entryID = entry?.id else { return }
        try? journalRepository.setFavourite(entryID: entryID, isFavourite: !isFavourite)
        load()
    }

    func setMood(_ mood: Mood?) {
        guard let entryID = entry?.id else { return }
        try? journalRepository.setMood(entryID: entryID, mood: mood)
        load()
    }

    func setTagLabels(_ labels: Set<String>) {
        guard let entryID = entry?.id else { return }
        let tags = labels.compactMap { try? journalRepository.findOrCreateTag(label: $0) }
        try? journalRepository.setTags(entryID: entryID, tags: tags)
        load()
    }

    func delete(deletionService: DeletionService) {
        guard let entryID = entry?.id else { return }
        try? deletionService.deleteEntry(id: entryID)
        entry = nil
        note = ""
    }

    private static func sortedMessages(_ conversation: AIConversation?) -> [AIMessage] {
        guard let conversation else { return [] }
        return ((conversation.messages as? Set<AIMessage>) ?? []).sorted {
            ($0.createdAt ?? .distantPast) < ($1.createdAt ?? .distantPast)
        }
    }
}
