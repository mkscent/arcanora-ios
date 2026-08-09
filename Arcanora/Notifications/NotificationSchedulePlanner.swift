//
//  NotificationSchedulePlanner.swift
//  Arcanora
//
//  §15 step 5: the single cross-category gate enforcing "2 notifications per day, across
//  every category, no exceptions." This is a pure function over plain inputs — no
//  `UNUserNotificationCenter`, no Core Data — so the cap, quiet-hours interaction, and
//  per-category timing can all be exercised directly in tests without touching the
//  notification system at all. `NotificationScheduler` is the thin adapter that turns
//  this plan into real `UNNotificationRequest`s.
//

import Foundation

struct NotificationCategoryPreference: Equatable {
    let isEnabled: Bool
    /// `nil` means "use the category's own default time" (`NotificationCategory.defaultTimeComponents`).
    let timeOfDay: Date?
}

struct ScheduledNotification: Equatable {
    let category: NotificationCategory
    let fireDate: Date
    let copy: NotificationCopy
}

enum NotificationSchedulePlanner {
    static let dailyCapCount = 2

    /// Deterministic tie-break when more than `dailyCapCount` categories qualify on the
    /// same day: Daily Card first (the default, expected-every-day habit cue), then
    /// Monthly Reflection ("the highest-value notification in the product" per §15 —
    /// never silently dropped in favor of a lower-value category), then Weekly
    /// Reflection, then the targeted/opt-in categories last.
    static let priorityOrder: [NotificationCategory] = [.dailyCard, .monthlyReflection, .weeklyReflection, .reflectionReminder, .lifecycle]

    /// - Parameters:
    ///   - preferences: only categories present *and* `isEnabled` are ever scheduled.
    ///   - reflectionReminderEligibleToday: file 13/15's "draws but rarely journals"
    ///     signal, evaluated by the caller — this function doesn't compute it, only
    ///     consumes it, and only for day offset 0 (see the type's own doc comment on why
    ///     this category can't be planned further ahead than "today").
    ///   - lifecycleEligibleToday: the weekly (all-lifecycle-types-combined) cap's result,
    ///     also evaluated by the caller (it depends on `NotificationPreference.lastSentAt`,
    ///     a Core Data read `NotificationScheduler` owns).
    static func plan(
        preferences: [NotificationCategory: NotificationCategoryPreference],
        reflectionReminderEligibleToday: Bool,
        lifecycleEligibleToday: Bool,
        quietHoursStart: Date?,
        quietHoursEnd: Date?,
        from startDate: Date,
        daysAhead: Int,
        calendar: Calendar
    ) -> [ScheduledNotification] {
        var results: [ScheduledNotification] = []

        for dayOffset in 0..<max(daysAhead, 0) {
            guard let day = calendar.date(byAdding: .day, value: dayOffset, to: startDate) else { continue }
            let candidates = candidates(
                for: day,
                dayOffset: dayOffset,
                preferences: preferences,
                reflectionReminderEligibleToday: reflectionReminderEligibleToday,
                lifecycleEligibleToday: lifecycleEligibleToday,
                calendar: calendar
            )

            var scheduledCountToday = 0
            for candidate in candidates.sorted(by: { priorityIndex($0.category) < priorityIndex($1.category) }) {
                guard scheduledCountToday < dailyCapCount else { break }
                guard let resolvedDate = QuietHoursPolicy.resolve(
                    candidateFireDate: candidate.fireDate,
                    quietHoursStart: quietHoursStart,
                    quietHoursEnd: quietHoursEnd,
                    category: candidate.category,
                    calendar: calendar
                ) else { continue }

                results.append(ScheduledNotification(category: candidate.category, fireDate: resolvedDate, copy: NotificationCopyBook.copy(for: candidate.category)))
                scheduledCountToday += 1
            }
        }

        return results
    }

    private static func priorityIndex(_ category: NotificationCategory) -> Int {
        priorityOrder.firstIndex(of: category) ?? priorityOrder.count
    }

    private static func candidates(
        for day: Date,
        dayOffset: Int,
        preferences: [NotificationCategory: NotificationCategoryPreference],
        reflectionReminderEligibleToday: Bool,
        lifecycleEligibleToday: Bool,
        calendar: Calendar
    ) -> [(category: NotificationCategory, fireDate: Date)] {
        var results: [(NotificationCategory, Date)] = []

        func fireDate(for category: NotificationCategory, preference: NotificationCategoryPreference) -> Date {
            let components = preference.timeOfDay.map { calendar.dateComponents([.hour, .minute], from: $0) }
            let hour = components?.hour ?? category.defaultTimeComponents.hour
            let minute = components?.minute ?? category.defaultTimeComponents.minute
            var dayComponents = calendar.dateComponents([.year, .month, .day], from: day)
            dayComponents.hour = hour
            dayComponents.minute = minute
            dayComponents.second = 0
            return calendar.date(from: dayComponents) ?? day
        }

        if let preference = preferences[.dailyCard], preference.isEnabled {
            results.append((.dailyCard, fireDate(for: .dailyCard, preference: preference)))
        }

        if dayOffset == 0, reflectionReminderEligibleToday,
           let preference = preferences[.reflectionReminder], preference.isEnabled {
            results.append((.reflectionReminder, fireDate(for: .reflectionReminder, preference: preference)))
        }

        if calendar.component(.weekday, from: day) == 1, // Sunday, Gregorian
           let preference = preferences[.weeklyReflection], preference.isEnabled {
            results.append((.weeklyReflection, fireDate(for: .weeklyReflection, preference: preference)))
        }

        if calendar.component(.day, from: day) == 1, // 1st of the month
           let preference = preferences[.monthlyReflection], preference.isEnabled {
            results.append((.monthlyReflection, fireDate(for: .monthlyReflection, preference: preference)))
        }

        if dayOffset == 0, lifecycleEligibleToday,
           let preference = preferences[.lifecycle], preference.isEnabled {
            results.append((.lifecycle, fireDate(for: .lifecycle, preference: preference)))
        }

        return results
    }
}
