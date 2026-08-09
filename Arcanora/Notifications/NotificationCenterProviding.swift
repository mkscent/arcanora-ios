//
//  NotificationCenterProviding.swift
//  Arcanora
//
//  Thin protocol wrapper around the exact `UNUserNotificationCenter` surface
//  `NotificationScheduler` needs — matches the SDK's own method signatures exactly, so
//  `UNUserNotificationCenter` conforms via an empty extension (same pattern as this app's
//  other single-file SDK boundaries: `PersistenceController` for CloudKit,
//  `RevenueCatEntitlementService` for RevenueCat). Lets tests substitute an in-memory fake
//  instead of touching the real, process-wide notification center.
//

import Foundation
import UserNotifications

protocol NotificationCenterProviding: AnyObject {
    func pendingNotificationRequests() async -> [UNNotificationRequest]
    func add(_ request: UNNotificationRequest) async throws
    func removePendingNotificationRequests(withIdentifiers identifiers: [String])
    func notificationSettings() async -> UNNotificationSettings
}

extension UNUserNotificationCenter: NotificationCenterProviding {}
