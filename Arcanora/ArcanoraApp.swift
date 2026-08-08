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
    private let persistenceController = PersistenceController.shared

    init() {
        let context = persistenceController.container.viewContext

        // Fetch-or-create the singleton User graph on launch. This never blocks on
        // CloudKit — it only touches the local store (§16.2).
        _ = try? CoreDataUserRepository(context: context).currentUser()
        persistenceController.syncStatusMonitor.beginMonitoring()

        // Bundled content load: zero network dependency, safe to re-run (§16.1, §16.5).
        do {
            try ContentLoader(context: context).loadBundledContentIfNeeded()
        } catch {
            assertionFailure("Failed to load bundled content: \(error)")
        }

        #if DEBUG
        if let issues = try? ContentIntegrityChecker.check(context: context), !issues.isEmpty {
            assertionFailure("Content integrity check failed:\n" + issues.map(\.description).joined(separator: "\n"))
        }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(\.managedObjectContext, persistenceController.container.viewContext)
                .environmentObject(persistenceController.syncStatusMonitor)
        }
    }
}
