//
//  QuietHoursPolicy.swift
//  Arcanora
//
//  §15 step 4: a user-configurable window during which nothing fires. Daily Card queues
//  to the window's end (it's a standing daily habit cue — worth still delivering once
//  quiet hours pass); everything else drops (same-day reflection prompts and lifecycle
//  messages are time-sensitive — a Sunday-evening summary delivered at 7am Monday isn't
//  the same message anymore).
//
//  Pure and Core-Data-free, like `DrawEngine.localDateString(for:timeZone:)` — only
//  hour/minute of `quietHoursStart`/`quietHoursEnd` matter (they're stored the same way
//  `Preferences`/`NotificationPreference.timeOfDay` already are: an arbitrary-dated `Date`
//  whose calendar day is never meaningful, only its time components).
//

import Foundation

enum QuietHoursBehavior {
    case queueUntilWindowEnd
    case drop
}

enum QuietHoursPolicy {
    static func behavior(for category: NotificationCategory) -> QuietHoursBehavior {
        category == .dailyCard ? .queueUntilWindowEnd : .drop
    }

    /// `nil` return means "drop this notification entirely." A non-`nil` return is either
    /// the original `candidateFireDate` (outside quiet hours, or no quiet hours
    /// configured) or an adjusted date at the window's end (queued).
    static func resolve(
        candidateFireDate: Date,
        quietHoursStart: Date?,
        quietHoursEnd: Date?,
        category: NotificationCategory,
        calendar: Calendar
    ) -> Date? {
        guard let quietHoursStart, let quietHoursEnd else { return candidateFireDate }
        guard isWithinQuietHours(candidateFireDate, start: quietHoursStart, end: quietHoursEnd, calendar: calendar) else {
            return candidateFireDate
        }

        switch behavior(for: category) {
        case .drop:
            return nil
        case .queueUntilWindowEnd:
            return nextOccurrence(ofTimeOfDay: quietHoursEnd, onOrAfter: candidateFireDate, calendar: calendar)
        }
    }

    /// Minutes-since-midnight comparison, handling an overnight window (e.g. 22:00–07:00)
    /// where `start > end` by clock time.
    static func isWithinQuietHours(_ date: Date, start: Date, end: Date, calendar: Calendar) -> Bool {
        let candidateMinutes = minutesSinceMidnight(date, calendar: calendar)
        let startMinutes = minutesSinceMidnight(start, calendar: calendar)
        let endMinutes = minutesSinceMidnight(end, calendar: calendar)

        if startMinutes == endMinutes {
            return false // a zero-width window means "no quiet hours," not "always quiet."
        }
        if startMinutes < endMinutes {
            return candidateMinutes >= startMinutes && candidateMinutes < endMinutes
        }
        // Overnight: quiet from `start` through midnight, then midnight through `end`.
        return candidateMinutes >= startMinutes || candidateMinutes < endMinutes
    }

    private static func minutesSinceMidnight(_ date: Date, calendar: Calendar) -> Int {
        let components = calendar.dateComponents([.hour, .minute], from: date)
        return (components.hour ?? 0) * 60 + (components.minute ?? 0)
    }

    /// The next `Date` on-or-after `onOrAfter` whose time-of-day matches `timeOfDay`'s
    /// hour/minute — same day if `onOrAfter`'s time hasn't passed it yet, otherwise the
    /// next day. Used to land a queued notification exactly at quiet hours' end.
    private static func nextOccurrence(ofTimeOfDay timeOfDay: Date, onOrAfter: Date, calendar: Calendar) -> Date {
        let timeComponents = calendar.dateComponents([.hour, .minute], from: timeOfDay)
        var dayComponents = calendar.dateComponents([.year, .month, .day], from: onOrAfter)
        dayComponents.hour = timeComponents.hour
        dayComponents.minute = timeComponents.minute
        dayComponents.second = 0

        guard let candidate = calendar.date(from: dayComponents) else { return onOrAfter }
        if candidate >= onOrAfter {
            return candidate
        }
        return calendar.date(byAdding: .day, value: 1, to: candidate) ?? candidate
    }
}
