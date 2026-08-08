//
//  JournalLockController.swift
//  Arcanora
//
//  §17.2: a lock indicator + Face ID/passcode toggle for the whole Journal tab, built
//  directly into the tab (step 7), not buried in Settings. Also owns the app-switcher
//  privacy behavior (§21.3): while locking is enabled, the tab re-locks the instant the
//  scene stops being active, so `JournalTabView` swaps to a content-free placeholder
//  before the system captures the app-switcher snapshot — no `UIWindow`/`UIApplication`
//  overlay needed, since the SwiftUI content itself is what gets snapshotted.
//

import Combine
import Foundation
import SwiftUI

@MainActor
final class JournalLockController: ObservableObject {
    @Published private(set) var isUnlocked = false
    @Published private(set) var isAuthenticating = false
    @Published var authenticationFailedMessage: String?

    private let preferencesRepository: PreferencesRepository
    private let authenticator: BiometricAuthenticating

    init(
        preferencesRepository: PreferencesRepository,
        authenticator: BiometricAuthenticating = LAContextBiometricAuthenticator()
    ) {
        self.preferencesRepository = preferencesRepository
        self.authenticator = authenticator
    }

    var isLockEnabled: Bool {
        (try? preferencesRepository.currentPreferences().journalLockEnabled) ?? false
    }

    func setLockEnabled(_ enabled: Bool) {
        try? preferencesRepository.setJournalLockEnabled(enabled)
        objectWillChange.send()
        if !enabled {
            isUnlocked = true
        }
    }

    /// Called from `JournalTabView`'s `.onAppear`/whenever the tab becomes visible again.
    func handleTabBecameVisible() {
        guard isLockEnabled, !isUnlocked else {
            if !isLockEnabled { isUnlocked = true }
            return
        }
        Task { await authenticate() }
    }

    func authenticate() async {
        guard !isAuthenticating else { return }
        isAuthenticating = true
        let success = await authenticator.authenticate(reason: "Unlock your journal")
        isAuthenticating = false
        if success {
            isUnlocked = true
            authenticationFailedMessage = nil
        } else {
            authenticationFailedMessage = "Face ID or passcode is required to view your journal."
        }
    }

    func handleScenePhaseChange(_ phase: ScenePhase) {
        guard isLockEnabled, phase != .active else { return }
        isUnlocked = false
    }
}
