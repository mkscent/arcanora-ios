//
//  PrivacyViewModel.swift
//  Arcanora
//
//  §17/file 18 step 2: the live payload preview is regenerated from the user's own most
//  recent reading using the exact same `AIContextBuilder` code path a real request would
//  use — file 10 has no live gateway in this codebase (see docs/ai-gateway/), so nothing
//  is ever actually transmitted, which makes this reconstruction *more* accurate than a
//  cached "last sent" copy would be: it always reflects current consent state honestly,
//  never a stale snapshot from before a toggle changed.
//

import Combine
import CoreData
import Foundation

@MainActor
final class PrivacyViewModel: ObservableObject {
    @Published private(set) var aiInterpretationEnabled = true
    @Published private(set) var historyConsent = false
    @Published private(set) var journalConsent = false
    @Published private(set) var livePayloadPreview: String?

    private let preferencesRepository: PreferencesRepository
    private let readingRepository: ReadingRepository
    private let contextBuilder: AIContextBuilder

    init(preferencesRepository: PreferencesRepository, readingRepository: ReadingRepository, contextBuilder: AIContextBuilder) {
        self.preferencesRepository = preferencesRepository
        self.readingRepository = readingRepository
        self.contextBuilder = contextBuilder
    }

    func load() async {
        if let preferences = try? preferencesRepository.currentPreferences() {
            aiInterpretationEnabled = preferences.aiInterpretationEnabled
            historyConsent = preferences.aiHistoryConsent
            journalConsent = preferences.aiJournalConsent
        }
        await refreshLivePayloadPreview()
    }

    func setAIInterpretationEnabled(_ enabled: Bool) {
        aiInterpretationEnabled = enabled
        try? preferencesRepository.setAIInterpretationEnabled(enabled)
    }

    func setHistoryConsent(_ granted: Bool) {
        historyConsent = granted
        try? preferencesRepository.setAIHistoryConsent(granted)
        Task { await refreshLivePayloadPreview() }
    }

    func setJournalConsent(_ granted: Bool) {
        journalConsent = granted
        try? preferencesRepository.setAIJournalConsent(granted)
        Task { await refreshLivePayloadPreview() }
    }

    private func refreshLivePayloadPreview() async {
        guard let recent = try? readingRepository.recentReadings(limit: 1).first else {
            livePayloadPreview = nil
            return
        }
        let payload = await contextBuilder.buildInterpretationPayload(for: recent)
        livePayloadPreview = payload.serialized
    }
}

extension PrivacyViewModel {
    static func makeDefault(context: NSManagedObjectContext) -> PrivacyViewModel? {
        let contentRepository = CoreDataContentRepository(context: context)
        guard let deck = try? contentRepository.defaultDeck() else { return nil }

        let readingRepository = CoreDataReadingRepository(context: context)
        let journalRepository = CoreDataJournalRepository(context: context)
        let userRepository = CoreDataUserRepository(context: context)
        let profileRepository = CoreDataProfileRepository(context: context, userRepository: userRepository)
        let preferencesRepository = CoreDataPreferencesRepository(context: context, userRepository: userRepository)
        let contextBuilder = AIContextBuilder(
            readingRepository: readingRepository,
            journalRepository: journalRepository,
            profileRepository: profileRepository,
            preferencesRepository: preferencesRepository,
            contentRepository: contentRepository,
            deck: deck
        )

        return PrivacyViewModel(
            preferencesRepository: preferencesRepository,
            readingRepository: readingRepository,
            contextBuilder: contextBuilder
        )
    }
}
