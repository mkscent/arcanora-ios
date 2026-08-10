//
//  ArcanoraApp.swift
//  Arcanora
//
//  Created by Crescent Musyoki on 08/08/2026.
//

import CoreData
import SwiftUI

@main
struct ArcanoraApp: App {
    /// §16 step 4: cached entitlement is honored offline for 7 days, then degrades to
    /// free — never deletes any content, only gates access.
    static let offlineEntitlementGracePeriod: TimeInterval = 7 * 24 * 60 * 60

    private let persistenceController = PersistenceController.shared
    private let paywallPresenter: PaywallPresenter
    private let accountResetCoordinator = AccountResetCoordinator()
    private let deepLinkCoordinator = DeepLinkCoordinator()
    /// §6.10: backs the app-wide `StatusBanner`, mounted once at `ContentView`'s root so
    /// every tab reflects connectivity consistently — separate from any per-feature
    /// `NetworkStatusMonitor` instance (e.g. the reading flow's own), which exists for
    /// gating AI entry points specifically, not for chrome-level display.
    private let networkStatusMonitor = NetworkStatusMonitor()
    /// Talks to the live Content API (file 09) to keep bundled content current without an
    /// app release. Fired at launch and on every foreground below — there's no
    /// background-task infrastructure in this codebase yet (same constraint noted on the
    /// journal purge sweep above), so "regularly" means "as often as the app is opened or
    /// resumed," not a scheduled background refresh.
    private let contentUpdateService: ContentUpdateService

    @Environment(\.scenePhase) private var scenePhase

    init() {
        let context = persistenceController.container.viewContext

        // Fetch-or-create the singleton User graph on launch. This never blocks on
        // CloudKit — it only touches the local store (§16.2).
        _ = try? CoreDataUserRepository(context: context).currentUser()
        persistenceController.syncStatusMonitor.beginMonitoring()
        networkStatusMonitor.beginMonitoring()

        // Best-effort purge sweep (file 13 step 10) — bounded by how often the app is
        // opened, since there's no background-task infrastructure to run this while the
        // app isn't running at all.
        let journalRepository = CoreDataJournalRepository(context: context)
        _ = try? JournalDeletionService(journalRepository: journalRepository).purgeExpiredJournalEntries(now: Date())

        // §16 step 2/4: RevenueCat is server-side receipt validation, never a
        // client-only entitlement grant. Using the RevenueCat test API key for now;
        // swap for the real public API key once App Store Connect products are
        // configured (external to this codebase, per the implementation brief's own
        // scope note).
        RevenueCatEntitlementService.configure(apiKey: "test_hiqgRNAnfBQbSSeFcPjrphRyaVL")

        let userRepository = CoreDataUserRepository(context: context)
        let subscriptionRepository = CoreDataSubscriptionRepository(context: context, userRepository: userRepository)
        // Evaluated before the fresh sync below so a genuinely-stale cache degrades even
        // if this launch also happens to be offline — never touches Reading/JournalEntry,
        // only the cached tier (file 16 step 4).
        _ = try? subscriptionRepository.degradeToFreeIfStale(now: Date(), offlineGracePeriod: ArcanoraApp.offlineEntitlementGracePeriod)

        let entitlementService = RevenueCatEntitlementService(subscriptionRepository: subscriptionRepository)
        paywallPresenter = PaywallPresenter(subscriptionRepository: subscriptionRepository, entitlementService: entitlementService)
        Task { await entitlementService.syncEntitlement() }

        // Bundled content load: zero network dependency, safe to re-run (§16.1, §16.5).
        let contentLoader = ContentLoader(context: context)
        do {
            try contentLoader.loadBundledContentIfNeeded()
        } catch {
            assertionFailure("Failed to load bundled content: \(error)")
        }

        #if DEBUG
        if let issues = try? ContentIntegrityChecker.check(context: context), !issues.isEmpty {
            assertionFailure("Content integrity check failed:\n" + issues.map(\.description).joined(separator: "\n"))
        }
        #endif

        let contentUpdateService = ContentUpdateService(apiClient: RemoteContentAPIClient(), loader: contentLoader)
        self.contentUpdateService = contentUpdateService
        Task { await ArcanoraApp.refreshContent(contentUpdateService) }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(\.managedObjectContext, persistenceController.container.viewContext)
                .environmentObject(persistenceController.syncStatusMonitor)
                .environmentObject(paywallPresenter)
                .environmentObject(accountResetCoordinator)
                .environmentObject(networkStatusMonitor)
                .environmentObject(deepLinkCoordinator)
        }
        .onChange(of: scenePhase) { _, newPhase in
            guard newPhase == .active else { return }
            Task { await ArcanoraApp.refreshContent(contentUpdateService) }
        }
    }

    /// Best-effort: offline or a backend hiccup just means the on-device store stays on
    /// whatever content it last successfully applied — content is always usable offline
    /// (§16.1), a failed refresh is never surfaced as an error to the user.
    @MainActor
    private static func refreshContent(_ service: ContentUpdateService) async {
        _ = try? await service.checkForUpdates()
    }
}
