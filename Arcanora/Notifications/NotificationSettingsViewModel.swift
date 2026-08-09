//
//  NotificationSettingsViewModel.swift
//  Arcanora
//
//  §15 step 6: per-category toggles + the quiet-hours window, reachable from Profile.
//  Every mutation re-derives the full schedule immediately (`NotificationScheduler`
//  always clears+rebuilds, so this is cheap and never leaves a stale request behind).
//

import Combine
import Foundation
import UserNotifications

struct NotificationCategoryRow: Identifiable, Equatable {
    let category: NotificationCategory
    var isEnabled: Bool
    var timeOfDay: Date
    var id: String { category.rawValue }
}

@MainActor
final class NotificationSettingsViewModel: ObservableObject {
    @Published private(set) var rows: [NotificationCategoryRow] = []
    @Published var quietHoursEnabled: Bool = false
    @Published var quietHoursStart: Date = NotificationSettingsViewModel.defaultTime(hour: 22, minute: 0)
    @Published var quietHoursEnd: Date = NotificationSettingsViewModel.defaultTime(hour: 8, minute: 0)
    @Published private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined
    @Published private(set) var canReAskPermission = false

    private let preferencesRepository: PreferencesRepository
    private let scheduler: NotificationScheduler
    private let permissionRequester: NotificationPermissionRequesting
    private let notificationCenter: NotificationCenterProviding
    private let now: () -> Date

    init(
        preferencesRepository: PreferencesRepository,
        scheduler: NotificationScheduler,
        permissionRequester: NotificationPermissionRequesting,
        notificationCenter: NotificationCenterProviding = UNUserNotificationCenter.current(),
        now: @escaping () -> Date = Date.init
    ) {
        self.preferencesRepository = preferencesRepository
        self.scheduler = scheduler
        self.permissionRequester = permissionRequester
        self.notificationCenter = notificationCenter
        self.now = now
    }

    func load() async {
        let saved = (try? preferencesRepository.notificationPreferences()) ?? []
        let byCategory = Dictionary(uniqueKeysWithValues: saved.compactMap { pref -> (NotificationCategory, NotificationPreference)? in
            guard let category = pref.category.flatMap(NotificationCategory.init(rawValue:)) else { return nil }
            return (category, pref)
        })

        rows = NotificationCategory.allCases.map { category in
            if let saved = byCategory[category] {
                let time = saved.timeOfDay ?? Self.defaultTime(hour: category.defaultTimeComponents.hour, minute: category.defaultTimeComponents.minute)
                return NotificationCategoryRow(category: category, isEnabled: saved.isEnabled, timeOfDay: time)
            }
            return NotificationCategoryRow(
                category: category,
                isEnabled: category.isEnabledByDefault,
                timeOfDay: Self.defaultTime(hour: category.defaultTimeComponents.hour, minute: category.defaultTimeComponents.minute)
            )
        }

        if let general = try? preferencesRepository.currentPreferences() {
            quietHoursEnabled = general.quietHoursStart != nil && general.quietHoursEnd != nil
            quietHoursStart = general.quietHoursStart ?? quietHoursStart
            quietHoursEnd = general.quietHoursEnd ?? quietHoursEnd
        }

        authorizationStatus = await notificationCenter.notificationSettings().authorizationStatus
        canReAskPermission = NotificationPermissionReAskPolicy.canReAsk(lastRequestedAt: NotificationPermissionRequestStore.lastRequestedAt, now: now())
    }

    func setEnabled(_ isEnabled: Bool, for category: NotificationCategory) {
        guard let index = rows.firstIndex(where: { $0.category == category }) else { return }
        rows[index].isEnabled = isEnabled
        persist(row: rows[index])
    }

    func setTime(_ time: Date, for category: NotificationCategory) {
        guard let index = rows.firstIndex(where: { $0.category == category }) else { return }
        rows[index].timeOfDay = time
        persist(row: rows[index])
    }

    func setQuietHoursEnabled(_ enabled: Bool) {
        quietHoursEnabled = enabled
        persistQuietHours()
    }

    func setQuietHoursStart(_ date: Date) {
        quietHoursStart = date
        persistQuietHours()
    }

    func setQuietHoursEnd(_ date: Date) {
        quietHoursEnd = date
        persistQuietHours()
    }

    /// §15 step 2: only ever called from this contextual entry point — never a blind
    /// system-level re-prompt, and only reachable in the UI once `canReAskPermission`
    /// (the 14-day cooldown) is true.
    func requestPermissionAgain() async {
        _ = await permissionRequester.requestAuthorization()
        await load()
    }

    private func persist(row: NotificationCategoryRow) {
        try? preferencesRepository.setNotificationPreference(category: row.category.rawValue, isEnabled: row.isEnabled, timeOfDay: row.timeOfDay)
        Task { await scheduler.rescheduleAll() }
    }

    private func persistQuietHours() {
        try? preferencesRepository.setQuietHours(start: quietHoursEnabled ? quietHoursStart : nil, end: quietHoursEnabled ? quietHoursEnd : nil)
        Task { await scheduler.rescheduleAll() }
    }

    private static func defaultTime(hour: Int, minute: Int) -> Date {
        var components = DateComponents()
        components.hour = hour
        components.minute = minute
        return Calendar.current.date(from: components) ?? Date()
    }
}
