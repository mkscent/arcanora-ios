//
//  PersistenceController.swift
//  Arcanora
//
//  ADR — Core Data vs SwiftData (file 01, step 1)
//  Chose Core Data + NSPersistentCloudKitContainer over SwiftData. §16.4 requires a
//  *custom* NSMergePolicy so concurrent journal-note edits retain both versions with a
//  timestamped divider rather than last-writer-wins. SwiftData's CloudKit sync story does
//  not expose custom merge-policy hooks as of iOS 17; Core Data does, directly. Revisit if
//  a future OS gives SwiftData the same control.
//
//  This is the only file that talks to Core Data / CloudKit types. Feature code depends on
//  the `Arcanora/Data/Repositories` protocols instead (§16.6 exit path: swapping or adding
//  a backend later touches this layer alone).
//

import CoreData
import CloudKit

final class PersistenceController {
    static let shared = PersistenceController()

    /// In-memory store for previews and unit tests — never touches disk or CloudKit.
    static var inMemory: PersistenceController { PersistenceController(inMemory: true) }

    let container: NSPersistentCloudKitContainer
    let syncStatusMonitor: SyncStatusMonitor

    /// Loaded once and reused by every container instance (including `.inMemory` in tests
    /// and previews) — reloading the model per instance registers duplicate
    /// `NSManagedObjectModel`s for the same classes, which Core Data logs as an ambiguous
    /// "multiple NSEntityDescriptions claim..." warning even though it's harmless.
    private static let model: NSManagedObjectModel = {
        guard
            let url = Bundle.main.url(forResource: "ArcanoraModel", withExtension: "momd"),
            let model = NSManagedObjectModel(contentsOf: url)
        else {
            fatalError("Could not load ArcanoraModel.momd from the main bundle.")
        }
        return model
    }()

    private init(inMemory: Bool = false) {
        container = NSPersistentCloudKitContainer(name: "ArcanoraModel", managedObjectModel: Self.model)

        guard let description = container.persistentStoreDescriptions.first else {
            fatalError("ArcanoraModel is missing a persistent store description.")
        }

        if inMemory {
            description.url = URL(fileURLWithPath: "/dev/null")
            description.cloudKitContainerOptions = nil
        } else {
            // Private database only — §16.1/§16.4. Arcanora never reads or writes a
            // shared or public CloudKit database; there is no shared state in the product.
            // TODO: The container identifier below assumes the default CloudKit container
            // Xcode creates for this bundle ID. Confirm it matches Signing & Capabilities →
            // iCloud → Containers once that capability is added in the Apple Developer portal.
            let cloudKitOptions = NSPersistentCloudKitContainerOptions(
                containerIdentifier: "iCloud.com.proodolabs.ios.Arcanora"
            )
            cloudKitOptions.databaseScope = .private
            description.cloudKitContainerOptions = cloudKitOptions
        }

        description.setOption(true as NSNumber, forKey: NSPersistentHistoryTrackingKey)
        description.setOption(true as NSNumber, forKey: NSPersistentStoreRemoteChangeNotificationPostOptionKey)

        let container = container
        container.loadPersistentStores { description, error in
            guard let error else { return }
            // A CloudKit container/entitlement mismatch (wrong team, container not yet
            // provisioned, dev-vs-prod environment drift) fails here — and local-only mode
            // must never crash or block (§16.2, §16.5), so this degrades to a plain local
            // store rather than trapping. Sync simply won't come up until the CloudKit
            // config is fixed; every read/write still works.
            NSLog("Arcanora: CloudKit-backed store failed to load (\(error)); retrying local-only.")
            let localDescription = description.url.map(NSPersistentStoreDescription.init(url:)) ?? NSPersistentStoreDescription()
            localDescription.shouldMigrateStoreAutomatically = true
            localDescription.shouldInferMappingModelAutomatically = true
            localDescription.setOption(true as NSNumber, forKey: NSPersistentHistoryTrackingKey)
            container.persistentStoreDescriptions = [localDescription]
            container.loadPersistentStores { _, retryError in
                if let retryError {
                    NSLog("Arcanora: local-only store also failed to load: \(retryError)")
                }
            }
        }

        container.viewContext.automaticallyMergesChangesFromParent = true
        container.viewContext.mergePolicy = JournalMergePolicy()
        container.viewContext.transactionAuthor = "app"

        syncStatusMonitor = SyncStatusMonitor(inMemory: inMemory)
    }

    /// A background context for repository writes, so callers never block on `viewContext`.
    func newBackgroundContext() -> NSManagedObjectContext {
        let context = container.newBackgroundContext()
        context.mergePolicy = JournalMergePolicy()
        context.transactionAuthor = "app"
        return context
    }
}
