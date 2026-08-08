//
//  NotificationPermissionRequesting.swift
//  Arcanora
//
//  This file owns the permission-request UI *moment* only (§7.2 step 6) — actually
//  turning the resulting preference into a scheduled local notification is file 17's job.
//  Protocol-wrapped so onboarding's view model doesn't have to touch UNUserNotificationCenter
//  directly, matching the pattern used for the AI client and subscription status elsewhere.
//

import Foundation
import UserNotifications

protocol NotificationPermissionRequesting {
    func requestAuthorization() async -> Bool
}

struct SystemNotificationPermissionRequester: NotificationPermissionRequesting {
    func requestAuthorization() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }
}
