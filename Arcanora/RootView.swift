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

        OnboardingFlowView(
            viewModel: OnboardingViewModel(
                profileRepository: profileRepository,
                preferencesRepository: preferencesRepository,
                onComplete: { isOnboardingCompleted = true }
            )
        )
    }
}

#Preview {
    RootView()
}
