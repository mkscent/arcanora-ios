//
//  NotificationScheduler.swift
//  Arcanora
//
//  §15: the thin adapter between `NotificationSchedulePlanner`'s pure plan and real
//  `UNNotificationRequest`s. Fully re-derives the schedule on every call — clears every
//  notification this app previously scheduled and rebuilds from the current preferences,
//  so there's never a stale or duplicate request sitting in the system. Call after any
//  preference change, after granting permission, and periodically (app foreground).
//

import CoreData
import Foundation
import UserNotifications

@MainActor
final class NotificationScheduler {
    static let identifierPrefix = "arcanora.notification."
    static let planningWindowDays = 14
    static let lifecycleWeeklyCapDays = 7

    private let notificationCenter: NotificationCenterProviding
    private let preferencesRepository: PreferencesRepository
    private let journalEngagementSignal: JournalEngagementSignalProviding
    private let calendar: Calendar
    private let now: () -> Date

    init(
        notificationCenter: NotificationCenterProviding = UNUserNotificationCenter.current(),
        preferencesRepository: PreferencesRepository,
        journalEngagementSignal: JournalEngagementSignalProviding,
        calendar: Calendar = .current,
        now: @escaping () -> Date = Date.init
    ) {
        self.notificationCenter = notificationCenter
        self.preferencesRepository = preferencesRepository
        self.journalEngagementSignal = journalEngagementSignal
        self.calendar = calendar
        self.now = now
    }

    func rescheduleAll() async {
        let existingIdentifiers = await notificationCenter.pendingNotificationRequests()
            .map(\.identifier)
            .filter { $0.hasPrefix(Self.identifierPrefix) }
        if !existingIdentifiers.isEmpty {
            notificationCenter.removePendingNotificationRequests(withIdentifiers: existingIdentifiers)
        }

        guard
            let rawPreferences = try? preferencesRepository.notificationPreferences(),
            let generalPreferences = try? preferencesRepository.currentPreferences()
        else { return }

        var categoryPreferences: [NotificationCategory: NotificationCategoryPreference] = [:]
        var lastSentAtByCategory: [NotificationCategory: Date] = [:]
        for raw in rawPreferences {
            guard let category = raw.category.flatMap(NotificationCategory.init(rawValue:)) else { continue }
            categoryPreferences[category] = NotificationCategoryPreference(isEnabled: raw.isEnabled, timeOfDay: raw.timeOfDay)
            if let lastSentAt = raw.lastSentAt {
                lastSentAtByCategory[category] = lastSentAt
            }
        }
        // A category the user has never touched still gets its documented default rather
        // than being treated as disabled.
        for category in NotificationCategory.allCases where categoryPreferences[category] == nil {
            categoryPreferences[category] = NotificationCategoryPreference(isEnabled: category.isEnabledByDefault, timeOfDay: nil)
        }

        let currentDate = now()
        let reflectionReminderEligible = (try? journalEngagementSignal.drawsButRarelyJournals(now: currentDate)) ?? false
        let lifecycleEligible: Bool = {
            guard let lastSentAt = lastSentAtByCategory[.lifecycle] else { return true }
            let daysSince = calendar.dateComponents([.day], from: lastSentAt, to: currentDate).day ?? Self.lifecycleWeeklyCapDays
            return daysSince >= Self.lifecycleWeeklyCapDays
        }()

        let plan = NotificationSchedulePlanner.plan(
            preferences: categoryPreferences,
            reflectionReminderEligibleToday: reflectionReminderEligible,
            lifecycleEligibleToday: lifecycleEligible,
            quietHoursStart: generalPreferences.quietHoursStart,
            quietHoursEnd: generalPreferences.quietHoursEnd,
            from: currentDate,
            daysAhead: Self.planningWindowDays,
            calendar: calendar
        )

        for scheduled in plan {
            let request = Self.makeRequest(scheduled, calendar: calendar)
            try? await notificationCenter.add(request)
            if scheduled.category == .lifecycle {
                try? preferencesRepository.markNotificationSent(category: scheduled.category.rawValue, at: currentDate)
            }
        }
    }

    private static func makeRequest(_ scheduled: ScheduledNotification, calendar: Calendar) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = scheduled.copy.title
        content.body = scheduled.copy.body
        content.sound = .default

        let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: scheduled.fireDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        let identifier = "\(identifierPrefix)\(scheduled.category.rawValue).\(Int(scheduled.fireDate.timeIntervalSince1970))"
        return UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
    }
}

// MARK: - Convenience construction

extension NotificationScheduler {
    /// Builds a scheduler from the default persistence stack — shared by every call site
    /// that needs to trigger a reschedule (onboarding, Settings, app foreground) so the
    /// wiring lives in exactly one place.
    static func makeDefault(context: NSManagedObjectContext) -> NotificationScheduler {
        let readingRepository = CoreDataReadingRepository(context: context)
        let journalRepository = CoreDataJournalRepository(context: context)
        let userRepository = CoreDataUserRepository(context: context)
        let preferencesRepository = CoreDataPreferencesRepository(context: context, userRepository: userRepository)
        let journalEngagementSignal = CoreDataJournalEngagementSignalProvider(readingRepository: readingRepository, journalRepository: journalRepository)
        return NotificationScheduler(preferencesRepository: preferencesRepository, journalEngagementSignal: journalEngagementSignal)
    }
}
