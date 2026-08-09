//
//  QuietHoursPolicyTests.swift
//  ArcanoraTests
//
//  Covers implementation file 17 step 4: an overnight (wraps past midnight) window is
//  detected correctly, Daily Card queues to the window's end while everything else drops,
//  and a notification outside the window is untouched.
//

import XCTest
@testable import Arcanora

final class QuietHoursPolicyTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    private func time(_ hour: Int, _ minute: Int, day: Int = 1) -> Date {
        calendar.date(from: DateComponents(year: 2027, month: 8, day: day, hour: hour, minute: minute))!
    }

    // MARK: - Overnight window detection

    func testOvernightWindowDetectsLateNightAndEarlyMorning() {
        let start = time(22, 0) // 22:00
        let end = time(7, 0)    // 07:00 — wraps past midnight

        XCTAssertTrue(QuietHoursPolicy.isWithinQuietHours(time(23, 30), start: start, end: end, calendar: calendar))
        XCTAssertTrue(QuietHoursPolicy.isWithinQuietHours(time(3, 0), start: start, end: end, calendar: calendar))
        XCTAssertFalse(QuietHoursPolicy.isWithinQuietHours(time(12, 0), start: start, end: end, calendar: calendar))
        XCTAssertFalse(QuietHoursPolicy.isWithinQuietHours(time(7, 0), start: start, end: end, calendar: calendar), "the end boundary itself is not inside the window")
    }

    func testSameDayWindowDetectsOnlyTheMiddleOfTheDay() {
        let start = time(13, 0)
        let end = time(15, 0)

        XCTAssertTrue(QuietHoursPolicy.isWithinQuietHours(time(14, 0), start: start, end: end, calendar: calendar))
        XCTAssertFalse(QuietHoursPolicy.isWithinQuietHours(time(12, 0), start: start, end: end, calendar: calendar))
        XCTAssertFalse(QuietHoursPolicy.isWithinQuietHours(time(16, 0), start: start, end: end, calendar: calendar))
    }

    func testZeroWidthWindowMeansNoQuietHours() {
        let sameTime = time(9, 0)
        XCTAssertFalse(QuietHoursPolicy.isWithinQuietHours(time(9, 0), start: sameTime, end: sameTime, calendar: calendar))
    }

    // MARK: - Resolution behavior per category (step 4)

    func testDailyCardQueuesToTheWindowsEnd() {
        let candidate = time(23, 0) // inside 22:00–07:00 quiet hours
        let resolved = QuietHoursPolicy.resolve(
            candidateFireDate: candidate, quietHoursStart: time(22, 0), quietHoursEnd: time(7, 0),
            category: .dailyCard, calendar: calendar
        )
        let resolvedComponents = resolved.map { calendar.dateComponents([.hour, .minute], from: $0) }
        XCTAssertEqual(resolvedComponents?.hour, 7)
        XCTAssertEqual(resolvedComponents?.minute, 0)
    }

    func testTimeSensitiveCategoriesDropInsideQuietHours() {
        let candidate = time(23, 0)
        for category: NotificationCategory in [.reflectionReminder, .weeklyReflection, .monthlyReflection, .lifecycle] {
            let resolved = QuietHoursPolicy.resolve(
                candidateFireDate: candidate, quietHoursStart: time(22, 0), quietHoursEnd: time(7, 0),
                category: category, calendar: calendar
            )
            XCTAssertNil(resolved, "\(category) must drop, not queue, inside quiet hours")
        }
    }

    func testNotificationOutsideTheWindowIsUnaffected() {
        let candidate = time(12, 0)
        let resolved = QuietHoursPolicy.resolve(
            candidateFireDate: candidate, quietHoursStart: time(22, 0), quietHoursEnd: time(7, 0),
            category: .dailyCard, calendar: calendar
        )
        XCTAssertEqual(resolved, candidate)
    }

    func testNoQuietHoursConfiguredNeverAltersAnything() {
        let candidate = time(23, 0)
        let resolved = QuietHoursPolicy.resolve(
            candidateFireDate: candidate, quietHoursStart: nil, quietHoursEnd: nil,
            category: .dailyCard, calendar: calendar
        )
        XCTAssertEqual(resolved, candidate)
    }
}
