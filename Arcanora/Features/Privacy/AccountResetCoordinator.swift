//
//  AccountResetCoordinator.swift
//  Arcanora
//
//  File 18's "delete everything" completes several navigation levels below `RootView`,
//  which decides onboarding vs. the main app from `Profile.onboardingCompletedAt` read
//  once on appear (§RootView) — it has no other way to learn the singleton `User` graph
//  was just replaced. This is the app-wide signal for that, the same environment-object
//  pattern `PaywallPresenter`/`SyncStatusMonitor` already use.
//

import Combine
import Foundation

@MainActor
final class AccountResetCoordinator: ObservableObject {
    @Published private(set) var resetToken = UUID()

    func notifyAccountWasReset() {
        resetToken = UUID()
    }
}
