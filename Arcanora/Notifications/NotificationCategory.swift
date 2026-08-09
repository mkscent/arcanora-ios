//
//  NotificationCategory.swift
//  Arcanora
//
//  §15's table, as independently schedulable categories. Deliberately no `.streak` case
//  — per §6.12, streaks display in Profile only and nowhere else, and "no code path exists
//  that could send a streak notification" is a literal structural requirement, not a
//  default-off setting. If a future engineer adds one, every switch over this enum below
//  becomes non-exhaustive and fails to compile — that's the actual enforcement mechanism,
//  not a comment asking nicely.
//

import Foundation

enum NotificationCategory: String, CaseIterable {
    case dailyCard
    case reflectionReminder
    case weeklyReflection
    case monthlyReflection
    case lifecycle

    /// §15: on by default only for Daily Card and the (V1.2) reflection summaries —
    /// everything targeted/re-engagement-flavored is opt-in.
    var isEnabledByDefault: Bool {
        switch self {
        case .dailyCard, .weeklyReflection, .monthlyReflection: return true
        case .reflectionReminder, .lifecycle: return false
        }
    }

    /// Used only when the user hasn't set a custom time for a category that has one.
    var defaultTimeComponents: (hour: Int, minute: Int) {
        switch self {
        case .dailyCard: return (8, 0)
        case .reflectionReminder: return (20, 0)
        case .weeklyReflection: return (18, 0)
        case .monthlyReflection: return (18, 0)
        case .lifecycle: return (12, 0)
        }
    }

    var displayName: String {
        switch self {
        case .dailyCard: return "Daily Card"
        case .reflectionReminder: return "Reflection Reminder"
        case .weeklyReflection: return "Weekly Reflection"
        case .monthlyReflection: return "Monthly Reflection"
        case .lifecycle: return "Occasional Updates"
        }
    }

    /// Only Daily Card and the reflection reminder have a genuinely user-meaningful time
    /// slot to adjust — weekly/monthly reflection are described in the PRD as fixed
    /// evening summaries, and lifecycle timing is inherently ad-hoc.
    var hasAdjustableTime: Bool {
        switch self {
        case .dailyCard, .reflectionReminder: return true
        case .weeklyReflection, .monthlyReflection, .lifecycle: return false
        }
    }
}

struct NotificationCopy: Equatable {
    let title: String
    let body: String
}

/// The one place notification copy lives — makes the §15 "Copy direction" human-review
/// checklist (step 7: no code-level tone enforcement is possible) apply to exactly one
/// file. Every string here is invitational and specific, never guilt-based ("you haven't
/// journaled," "don't lose your streak," "we miss you") — reviewed against that rule on
/// every change, and spot-checked automatically for the worst offenders in
/// `NotificationCopyBookTests`.
enum NotificationCopyBook {
    static func copy(for category: NotificationCategory) -> NotificationCopy {
        switch category {
        case .dailyCard:
            return NotificationCopy(title: "Arcanora", body: "Your card is waiting.")
        case .reflectionReminder:
            return NotificationCopy(title: "Arcanora", body: "A quiet moment to reflect on today's reading, if you'd like one.")
        case .weeklyReflection:
            return NotificationCopy(title: "Your week, reflected", body: "A look back at this week's readings is ready.")
        case .monthlyReflection:
            return NotificationCopy(title: "Your month, reflected", body: "Your monthly reflection is ready to read.")
        case .lifecycle:
            return NotificationCopy(title: "Arcanora", body: "Your cards are here whenever you're ready.")
        }
    }
}
