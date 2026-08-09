//
//  NotificationSchedulePlannerTests.swift
//  ArcanoraTests
//
//  Covers implementation file 17 step 5's cross-category hard cap ("2 notifications per
//  day, across every category, no exceptions") and step 3's per-category scheduling
//  rules (weekday/day-of-month gating, same-day-only targeted categories) — pure, no
//  Core Data, no UNUserNotificationCenter.
//

import XCTest
@testable import Arcanora

final class NotificationSchedulePlannerTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    private func allEnabled(timeOfDay: Date? = nil) -> [NotificationCategory: NotificationCategoryPreference] {
        Dictionary(uniqueKeysWithValues: NotificationCategory.allCases.map { ($0, NotificationCategoryPreference(isEnabled: true, timeOfDay: timeOfDay)) })
    }

    // MARK: - Hard cap (step 5)

    func testNeverSchedulesMoreThanTwoNotificationsOnASingleDay() {
        // August 1, 2027 is a Sunday *and* the 1st of the month — Daily Card, Weekly
        // Reflection, and Monthly Reflection all qualify the same day. Confirmed via
        // `calendar.component(.weekday:)`/`.day` below, not asserted blindly.
        let sunday1st = date(2027, 8, 1)
        XCTAssertEqual(calendar.component(.weekday, from: sunday1st), 1)
        XCTAssertEqual(calendar.component(.day, from: sunday1st), 1)

        let plan = NotificationSchedulePlanner.plan(
            preferences: allEnabled(),
            reflectionReminderEligibleToday: true,
            lifecycleEligibleToday: true,
            quietHoursStart: nil,
            quietHoursEnd: nil,
            from: sunday1st,
            daysAhead: 1,
            calendar: calendar
        )

        XCTAssertEqual(plan.count, NotificationSchedulePlanner.dailyCapCount, "5 categories qualified today; the cap must still hold at exactly 2")
    }

    func testCapRespectsThePriorityOrder() {
        let sunday1st = date(2027, 8, 1)
        let plan = NotificationSchedulePlanner.plan(
            preferences: allEnabled(),
            reflectionReminderEligibleToday: true,
            lifecycleEligibleToday: true,
            quietHoursStart: nil,
            quietHoursEnd: nil,
            from: sunday1st,
            daysAhead: 1,
            calendar: calendar
        )

        XCTAssertEqual(Set(plan.map(\.category)), [.dailyCard, .monthlyReflection], "highest-priority categories must win the 2 slots — dailyCard then monthlyReflection ahead of weeklyReflection")
    }

    // MARK: - Per-category scheduling rules (step 3)

    func testWeeklyReflectionOnlyFiresOnSunday() {
        let monday = date(2027, 8, 2)
        let preferences: [NotificationCategory: NotificationCategoryPreference] = [.weeklyReflection: NotificationCategoryPreference(isEnabled: true, timeOfDay: nil)]

        let plan = NotificationSchedulePlanner.plan(
            preferences: preferences, reflectionReminderEligibleToday: false, lifecycleEligibleToday: false,
            quietHoursStart: nil, quietHoursEnd: nil, from: monday, daysAhead: 1, calendar: calendar
        )
        XCTAssertTrue(plan.isEmpty)
    }

    func testMonthlyReflectionOnlyFiresOnTheFirst() {
        let secondOfMonth = date(2027, 8, 2)
        let preferences: [NotificationCategory: NotificationCategoryPreference] = [.monthlyReflection: NotificationCategoryPreference(isEnabled: true, timeOfDay: nil)]

        let plan = NotificationSchedulePlanner.plan(
            preferences: preferences, reflectionReminderEligibleToday: false, lifecycleEligibleToday: false,
            quietHoursStart: nil, quietHoursEnd: nil, from: secondOfMonth, daysAhead: 1, calendar: calendar
        )
        XCTAssertTrue(plan.isEmpty)
    }

    func testReflectionReminderOnlyPlannedForToday() {
        let start = date(2027, 8, 3)
        let preferences: [NotificationCategory: NotificationCategoryPreference] = [.reflectionReminder: NotificationCategoryPreference(isEnabled: true, timeOfDay: nil)]

        let plan = NotificationSchedulePlanner.plan(
            preferences: preferences, reflectionReminderEligibleToday: true, lifecycleEligibleToday: false,
            quietHoursStart: nil, quietHoursEnd: nil, from: start, daysAhead: 7, calendar: calendar
        )

        XCTAssertEqual(plan.count, 1, "the engagement signal is only evaluated for 'today,' never guessed at for future days")
    }

    func testDisabledCategoryNeverAppearsInThePlan() {
        let start = date(2027, 8, 3)
        let preferences: [NotificationCategory: NotificationCategoryPreference] = [.dailyCard: NotificationCategoryPreference(isEnabled: false, timeOfDay: nil)]

        let plan = NotificationSchedulePlanner.plan(
            preferences: preferences, reflectionReminderEligibleToday: false, lifecycleEligibleToday: false,
            quietHoursStart: nil, quietHoursEnd: nil, from: start, daysAhead: 7, calendar: calendar
        )
        XCTAssertTrue(plan.isEmpty)
    }

    func testDailyCardRecursEveryDayOfThePlanningWindow() {
        let start = date(2027, 8, 3)
        let preferences: [NotificationCategory: NotificationCategoryPreference] = [.dailyCard: NotificationCategoryPreference(isEnabled: true, timeOfDay: nil)]

        let plan = NotificationSchedulePlanner.plan(
            preferences: preferences, reflectionReminderEligibleToday: false, lifecycleEligibleToday: false,
            quietHoursStart: nil, quietHoursEnd: nil, from: start, daysAhead: 5, calendar: calendar
        )
        XCTAssertEqual(plan.count, 5)
    }

    func testCustomTimeOfDayIsHonoured() throws {
        let start = date(2027, 8, 3)
        let customTime = date(2000, 1, 1, 9, 30)
        let preferences: [NotificationCategory: NotificationCategoryPreference] = [.dailyCard: NotificationCategoryPreference(isEnabled: true, timeOfDay: customTime)]

        let plan = NotificationSchedulePlanner.plan(
            preferences: preferences, reflectionReminderEligibleToday: false, lifecycleEligibleToday: false,
            quietHoursStart: nil, quietHoursEnd: nil, from: start, daysAhead: 1, calendar: calendar
        )

        let components = calendar.dateComponents([.hour, .minute], from: try XCTUnwrap(plan.first?.fireDate))
        XCTAssertEqual(components.hour, 9)
        XCTAssertEqual(components.minute, 30)
    }
}
