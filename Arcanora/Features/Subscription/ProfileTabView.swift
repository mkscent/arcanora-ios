//
//  ProfileTabView.swift
//  Arcanora
//
//  Minimal stand-in, not the Profile/Settings screen — file 18 owns that in full (account
//  data, privacy controls, Settings → About, journal lock toggle, etc.). This exists only
//  because file 16 step 6 needs a real, reachable "Profile → Subscription" entry point,
//  and nothing in the app could reach one before this file (the Profile tab was a bare
//  placeholder). Expect file 18 to subsume this with a fuller screen.
//

import CoreData
import SwiftUI

struct ProfileTabView: View {
    @EnvironmentObject private var paywallPresenter: PaywallPresenter
    let subscriptionStatus: SubscriptionStatusProviding
    let context: NSManagedObjectContext

    @State private var isPremium = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        guard !isPremium else { return }
                        _ = paywallPresenter.present(.profileInitiated)
                    } label: {
                        HStack {
                            Text("Subscription")
                                .foregroundStyle(Color.textPrimary)
                            Spacer()
                            Text(isPremium ? "Premium" : "Free")
                                .foregroundStyle(Color.textTertiary)
                            if !isPremium {
                                Image(systemName: "chevron.right")
                                    .foregroundStyle(Color.textTertiary)
                            }
                        }
                    }
                    if isPremium {
                        Text("Manage or cancel in Settings \u{2192} Apple ID \u{2192} Subscriptions.")
                            .font(.caption)
                            .foregroundStyle(Color.textTertiary)
                    }
                }

                Section {
                    NavigationLink("Notifications") {
                        NotificationSettingsView(viewModel: makeNotificationSettingsViewModel())
                    }
                    if let privacyView = PrivacyView(context: context) {
                        NavigationLink("Privacy") {
                            privacyView
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.surfaceVoid)
            .listRowBackground(Color.surfaceCard)
            .navigationTitle("Profile")
        }
        .onAppear(perform: refreshTier)
    }

    private func refreshTier() {
        isPremium = (try? subscriptionStatus.isPremium()) ?? false
    }

    private func makeNotificationSettingsViewModel() -> NotificationSettingsViewModel {
        let userRepository = CoreDataUserRepository(context: context)
        let preferencesRepository = CoreDataPreferencesRepository(context: context, userRepository: userRepository)
        let scheduler = NotificationScheduler.makeDefault(context: context)
        let permissionCoordinator = NotificationPermissionCoordinator(scheduler: scheduler)
        return NotificationSettingsViewModel(
            preferencesRepository: preferencesRepository,
            scheduler: scheduler,
            permissionRequester: permissionCoordinator
        )
    }
}

extension ProfileTabView {
    init?() {
        let context = PersistenceController.shared.container.viewContext
        let userRepository = CoreDataUserRepository(context: context)
        self.init(subscriptionStatus: CoreDataSubscriptionStatusProvider(userRepository: userRepository), context: context)
    }
}
