//
//  PreferencesRepository.swift
//  Arcanora
//
//  App behaviour settings (§8.1 reversals, §17.1 AI personalisation consent, §17.2 Journal
//  lock, notification categories §15).
//

import CoreData

protocol PreferencesRepository {
    func currentPreferences() throws -> Preferences
    func setReversalsEnabled(_ enabled: Bool) throws
    /// §17.1/file 18 step 1: separately declinable from journal consent — never a single
    /// bundled toggle. Also marks the "asked" flag, so the contextual consent prompt
    /// knows not to ask again regardless of the answer.
    func setAIHistoryConsent(_ granted: Bool) throws
    func setAIJournalConsent(_ granted: Bool) throws
    /// File 18 step 3: the master toggle. When `false`, no AI interpretation of any kind
    /// runs — not even a plain, non-personalized one — so the app falls back to
    /// traditional card meanings only.
    func setAIInterpretationEnabled(_ enabled: Bool) throws
    func setJournalLockEnabled(_ enabled: Bool) throws
    func setQuietHours(start: Date?, end: Date?) throws
    func setPreferredDeckID(_ deckID: UUID?) throws

    func notificationPreferences() throws -> [NotificationPreference]
    func setNotificationPreference(category: String, isEnabled: Bool, timeOfDay: Date?) throws
    /// File 17's lifecycle weekly cap ("max one per week across all lifecycle types
    /// combined") reads this back via `NotificationPreference.lastSentAt` — the one write
    /// path for a field file 01 defined but nothing wrote until now.
    func markNotificationSent(category: String, at date: Date) throws
}

final class CoreDataPreferencesRepository: PreferencesRepository {
    private let context: NSManagedObjectContext
    private let userRepository: UserRepository

    init(context: NSManagedObjectContext, userRepository: UserRepository) {
        self.context = context
        self.userRepository = userRepository
    }

    func currentPreferences() throws -> Preferences {
        let user = try userRepository.currentUser()
        if let preferences = user.preferences {
            return preferences
        }
        let now = Date()
        let preferences = Preferences(context: context)
        preferences.id = UUID()
        preferences.reversalsEnabled = true
        preferences.aiHistoryConsentAsked = false
        preferences.aiHistoryConsent = false
        preferences.aiJournalConsentAsked = false
        preferences.aiJournalConsent = false
        preferences.aiInterpretationEnabled = true
        preferences.journalLockEnabled = false
        preferences.createdAt = now
        preferences.modifiedAt = now
        preferences.user = user
        try context.save()
        return preferences
    }

    func setReversalsEnabled(_ enabled: Bool) throws {
        let preferences = try currentPreferences()
        preferences.reversalsEnabled = enabled
        preferences.modifiedAt = Date()
        try context.save()
    }

    func setAIHistoryConsent(_ granted: Bool) throws {
        let preferences = try currentPreferences()
        preferences.aiHistoryConsentAsked = true
        preferences.aiHistoryConsent = granted
        preferences.modifiedAt = Date()
        try context.save()
    }

    func setAIJournalConsent(_ granted: Bool) throws {
        let preferences = try currentPreferences()
        preferences.aiJournalConsentAsked = true
        preferences.aiJournalConsent = granted
        preferences.modifiedAt = Date()
        try context.save()
    }

    func setAIInterpretationEnabled(_ enabled: Bool) throws {
        let preferences = try currentPreferences()
        preferences.aiInterpretationEnabled = enabled
        preferences.modifiedAt = Date()
        try context.save()
    }

    func setJournalLockEnabled(_ enabled: Bool) throws {
        let preferences = try currentPreferences()
        preferences.journalLockEnabled = enabled
        preferences.modifiedAt = Date()
        try context.save()
    }

    func setQuietHours(start: Date?, end: Date?) throws {
        let preferences = try currentPreferences()
        preferences.quietHoursStart = start
        preferences.quietHoursEnd = end
        preferences.modifiedAt = Date()
        try context.save()
    }

    func setPreferredDeckID(_ deckID: UUID?) throws {
        let preferences = try currentPreferences()
        preferences.preferredDeckID = deckID
        preferences.modifiedAt = Date()
        try context.save()
    }

    func notificationPreferences() throws -> [NotificationPreference] {
        let user = try userRepository.currentUser()
        let all = (user.notificationPreferences as? Set<NotificationPreference>) ?? []
        return all.sorted { ($0.category ?? "") < ($1.category ?? "") }
    }

    func setNotificationPreference(category: String, isEnabled: Bool, timeOfDay: Date?) throws {
        let user = try userRepository.currentUser()
        let existing = (user.notificationPreferences as? Set<NotificationPreference>)?
            .first { $0.category == category }

        let preference: NotificationPreference
        if let existing {
            preference = existing
        } else {
            let created = NotificationPreference(context: context)
            created.id = UUID()
            created.category = category
            created.createdAt = Date()
            created.user = user
            preference = created
        }

        preference.isEnabled = isEnabled
        preference.timeOfDay = timeOfDay
        preference.modifiedAt = Date()
        try context.save()
    }

    func markNotificationSent(category: String, at date: Date) throws {
        let user = try userRepository.currentUser()
        guard let preference = (user.notificationPreferences as? Set<NotificationPreference>)?.first(where: { $0.category == category }) else {
            return
        }
        preference.lastSentAt = date
        preference.modifiedAt = date
        try context.save()
    }
}
