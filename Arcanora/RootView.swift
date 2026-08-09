//
//  RootView.swift
//  Arcanora
//
//  Routes between onboarding (§7.2) and the main app based on `Profile.onboardingCompletedAt`.
//  Onboarding completes straight into an anonymous local account and Home — there is no
//  account-creation or sign-in screen anywhere in this app ([DECISION D-8]).
//

import CoreData
import SwiftUI

struct RootView: View {
    @State private var isOnboardingCompleted: Bool?
    @EnvironmentObject private var paywallPresenter: PaywallPresenter
    @EnvironmentObject private var accountResetCoordinator: AccountResetCoordinator
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            switch isOnboardingCompleted {
            case .none:
                // Momentary: the Core Data read below is effectively instant against the
                // local store, but this avoids ever flashing the wrong root view.
                Color.surfaceVoid.ignoresSafeArea()
            case .some(true):
                ContentView()
            case .some(false):
                onboardingFlow
            }
        }
        .onAppear(perform: refreshOnboardingStatus)
        .onChange(of: accountResetCoordinator.resetToken) { _, _ in
            // File 18's "delete everything": the singleton `User`/`Profile` were just
            // replaced several navigation levels below this view — re-derive from scratch
            // rather than assuming the reset always means "back to onboarding," since the
            // fetch-or-create in `FullAccountDeletionService` is the actual source of truth.
            refreshOnboardingStatus()
        }
        .onChange(of: scenePhase) { _, newPhase in
            // §15: keeps the rolling 14-day schedule populated and reflects any
            // preference change made elsewhere — cheap to re-derive, and
            // `NotificationScheduler.rescheduleAll()` always clears+rebuilds from
            // scratch, so calling it often is safe, not additive.
            guard newPhase == .active else { return }
            let context = PersistenceController.shared.container.viewContext
            Task { await NotificationScheduler.makeDefault(context: context).rescheduleAll() }
        }
        // One presentation point for both onboarding and the main app (file 16 step 6) —
        // whichever sub-tree calls `paywallPresenter.present(_:)` is reflected here.
        .appSheet(
            item: Binding(
                get: { paywallPresenter.activeTrigger },
                set: { if $0 == nil { paywallPresenter.dismiss() } }
            ),
            onDismiss: { paywallPresenter.handleSheetDismissed() }
        ) { trigger in
            PaywallView(
                viewModel: paywallPresenter.makeViewModel(for: trigger),
                onDismiss: { paywallPresenter.dismiss() },
                onCompleted: { paywallPresenter.handlePurchaseCompleted() }
            )
        }
    }

    private func refreshOnboardingStatus() {
        let context = PersistenceController.shared.container.viewContext
        let userRepository = CoreDataUserRepository(context: context)
        let profileRepository = CoreDataProfileRepository(context: context, userRepository: userRepository)
        isOnboardingCompleted = (try? profileRepository.currentProfile())?.onboardingCompletedAt != nil
    }

    @ViewBuilder
    private var onboardingFlow: some View {
        let context = PersistenceController.shared.container.viewContext
        let userRepository = CoreDataUserRepository(context: context)
        let profileRepository = CoreDataProfileRepository(context: context, userRepository: userRepository)
        let preferencesRepository = CoreDataPreferencesRepository(context: context, userRepository: userRepository)
        let notificationScheduler = NotificationScheduler.makeDefault(context: context)

        OnboardingFlowView(
            viewModel: OnboardingViewModel(
                profileRepository: profileRepository,
                preferencesRepository: preferencesRepository,
                notificationPermissionRequester: NotificationPermissionCoordinator(scheduler: notificationScheduler),
                onComplete: {
                    isOnboardingCompleted = true
                    // §14.2: the primary paywall moment — right after the first reading,
                    // its interpretation, and the journal-save opportunity all happened
                    // inside step 5, once the rest of onboarding (notifications) finishes
                    // too. Not frequency-capped (see `PaywallTriggerMoment.isSubjectToFrequencyCap`).
                    _ = paywallPresenter.present(.postOnboarding)
                }
            )
        )
    }
}

#Preview {
    RootView()
}
