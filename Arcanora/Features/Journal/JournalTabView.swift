//
//  JournalTabView.swift
//  Arcanora
//
//  §17.2/step 7: the lock gate for the whole tab. When locking is enabled, re-locking on
//  every scene-phase change away from `.active` (via `JournalLockController`) means the
//  locked placeholder — not journal content — is what's on screen the instant the system
//  captures an app-switcher snapshot, satisfying the "excluded from the snapshot" criterion
//  without any `UIWindow`-level overlay.
//

import CoreData
import SwiftUI

struct JournalTabView: View {
    @StateObject private var lockController: JournalLockController
    @StateObject private var timelineViewModel: JournalTimelineViewModel
    @Environment(\.scenePhase) private var scenePhase

    private let journalRepository: JournalRepository
    private let contentRepository: ContentRepository
    private let entitlementGate: EntitlementGate
    private let exportService: JournalExportService
    private let onPaywallTriggered: ((String) -> Void)?

    init(
        lockController: JournalLockController,
        timelineViewModel: JournalTimelineViewModel,
        journalRepository: JournalRepository,
        contentRepository: ContentRepository,
        entitlementGate: EntitlementGate,
        exportService: JournalExportService,
        onPaywallTriggered: ((String) -> Void)? = nil
    ) {
        _lockController = StateObject(wrappedValue: lockController)
        _timelineViewModel = StateObject(wrappedValue: timelineViewModel)
        self.journalRepository = journalRepository
        self.contentRepository = contentRepository
        self.entitlementGate = entitlementGate
        self.exportService = exportService
        self.onPaywallTriggered = onPaywallTriggered
    }

    var body: some View {
        Group {
            if lockController.isLockEnabled, !lockController.isUnlocked {
                JournalLockedView(
                    isAuthenticating: lockController.isAuthenticating,
                    failureMessage: lockController.authenticationFailedMessage,
                    onUnlock: { Task { await lockController.authenticate() } }
                )
            } else {
                JournalTimelineView(
                    viewModel: timelineViewModel,
                    lockController: lockController,
                    journalRepository: journalRepository,
                    contentRepository: contentRepository,
                    entitlementGate: entitlementGate,
                    exportService: exportService,
                    onPaywallTriggered: onPaywallTriggered
                )
            }
        }
        .onAppear { lockController.handleTabBecameVisible() }
        .onChange(of: scenePhase) { _, newPhase in
            lockController.handleScenePhaseChange(newPhase)
        }
    }
}

// MARK: - Convenience construction

extension JournalTabView {
    /// Builds the tab from the default persistence stack, mirroring `HomeView.init?()`.
    init(onPaywallTriggered: ((String) -> Void)? = nil) {
        let context = PersistenceController.shared.container.viewContext
        let journalRepository = CoreDataJournalRepository(context: context)
        let contentRepository = CoreDataContentRepository(context: context)
        let readingRepository = CoreDataReadingRepository(context: context)
        let userRepository = CoreDataUserRepository(context: context)
        let preferencesRepository = CoreDataPreferencesRepository(context: context, userRepository: userRepository)
        let subscriptionStatus = CoreDataSubscriptionStatusProvider(userRepository: userRepository)
        let entitlementGate = EntitlementGate(readingRepository: readingRepository, subscriptionStatus: subscriptionStatus)
        let deletionService = JournalDeletionService(journalRepository: journalRepository)

        self.init(
            lockController: JournalLockController(preferencesRepository: preferencesRepository),
            timelineViewModel: JournalTimelineViewModel(
                journalRepository: journalRepository,
                entitlementGate: entitlementGate,
                deletionService: deletionService
            ),
            journalRepository: journalRepository,
            contentRepository: contentRepository,
            entitlementGate: entitlementGate,
            exportService: OnDeviceJournalExportService(),
            onPaywallTriggered: onPaywallTriggered
        )
    }
}

struct JournalLockedView: View {
    let isAuthenticating: Bool
    let failureMessage: String?
    let onUnlock: () -> Void

    var body: some View {
        VStack(spacing: Spacing.space24) {
            Spacer()
            Image(systemName: "lock.fill")
                .font(.system(size: 40))
                .foregroundStyle(Color.textTertiary)
            Text("Your journal is locked")
                .font(.title2)
                .foregroundStyle(Color.textPrimary)
            if let failureMessage {
                Text(failureMessage)
                    .font(.caption)
                    .foregroundStyle(Color.accentBurgundy)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, Spacing.screenMargin)
            }
            SecondaryButton(title: isAuthenticating ? "Unlocking…" : "Unlock", action: onUnlock)
                .disabled(isAuthenticating)
                .padding(.horizontal, Spacing.screenMargin)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.surfaceVoid.ignoresSafeArea())
    }
}
