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
    func setAIPersonalizationConsent(_ enabled: Bool) throws
    func setJournalLockEnabled(_ enabled: Bool) throws
    func setQuietHours(start: Date?, end: Date?) throws
    func setPreferredDeckID(_ deckID: UUID?) throws

    func notificationPreferences() throws -> [NotificationPreference]
    func setNotificationPreference(category: String, isEnabled: Bool, timeOfDay: Date?) throws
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
        preferences.aiPersonalizationConsent = false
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

    func setAIPersonalizationConsent(_ enabled: Bool) throws {
        let preferences = try currentPreferences()
        preferences.aiPersonalizationConsent = enabled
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
}
