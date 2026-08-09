//
//  NotificationPermissionCoordinator.swift
//  Arcanora
//
//  Conforms to file 07's existing `NotificationPermissionRequesting` seam, so it drops
//  straight into `OnboardingViewModel`'s existing dependency injection in place of
//  `SystemNotificationPermissionRequester` — zero changes needed to file 07's own code or
//  tests. Adds exactly two things around the real system prompt: records the timestamp
//  step 2's re-ask cooldown reads, and (on grant) kicks off the first real schedule.
//

import Foundation

final class NotificationPermissionCoordinator: NotificationPermissionRequesting {
    private let systemRequester: NotificationPermissionRequesting
    private let scheduler: NotificationScheduler

    init(
        systemRequester: NotificationPermissionRequesting = SystemNotificationPermissionRequester(),
        scheduler: NotificationScheduler
    ) {
        self.systemRequester = systemRequester
        self.scheduler = scheduler
    }

    func requestAuthorization() async -> Bool {
        NotificationPermissionRequestStore.lastRequestedAt = Date()
        let granted = await systemRequester.requestAuthorization()
        if granted {
            await scheduler.rescheduleAll()
        }
        return granted
    }
}
