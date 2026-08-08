//
//  SyncStatus.swift
//  Arcanora
//
//  §16.4/§16.5: sync state is visible but quiet — a small indicator in Journal/Home, never
//  a modal, never a blocking spinner. This monitor only ever informs that indicator; it
//  never gates a read or write against the local store (§16.2 — the UI never waits on
//  CloudKit).
//

import CloudKit
import Combine
import CoreData

enum SyncStatus: Equatable {
    /// iCloud is available. Does not guarantee the latest write has propagated yet —
    /// CloudKit is eventually consistent (§16.4).
    case synced
    /// No iCloud account, iCloud Drive disabled for the app, or account otherwise
    /// unavailable. Everything still works locally (§16.5).
    case localOnly
    /// Writes continue locally and queue; nothing is dropped (§16.5).
    case storageFull
    case error(String)
}

@MainActor
final class SyncStatusMonitor: ObservableObject {
    @Published private(set) var status: SyncStatus = .localOnly

    private let inMemory: Bool
    private var identityObserver: NSObjectProtocol?
    private var eventObserver: NSObjectProtocol?

    init(inMemory: Bool) {
        self.inMemory = inMemory
    }

    deinit {
        if let identityObserver {
            NotificationCenter.default.removeObserver(identityObserver)
        }
        if let eventObserver {
            NotificationCenter.default.removeObserver(eventObserver)
        }
    }

    func beginMonitoring() {
        guard !inMemory else { return }

        refreshAccountStatus()

        identityObserver = NotificationCenter.default.addObserver(
            forName: .NSUbiquityIdentityDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.refreshAccountStatus()
        }

        eventObserver = NotificationCenter.default.addObserver(
            forName: NSPersistentCloudKitContainer.eventChangedNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            self?.handle(eventNotification: notification)
        }
    }

    private func refreshAccountStatus() {
        Task {
            let accountStatus = (try? await CKContainer.default().accountStatus()) ?? .couldNotDetermine
            switch accountStatus {
            case .available:
                status = .synced
            default:
                // .noAccount, .restricted, .couldNotDetermine, .temporarilyUnavailable —
                // all treated identically to local-only mode (§16.5).
                status = .localOnly
            }
        }
    }

    private func handle(eventNotification notification: Notification) {
        guard
            let event = notification.userInfo?[NSPersistentCloudKitContainer.eventNotificationUserInfoKey]
                as? NSPersistentCloudKitContainer.Event,
            event.endDate != nil
        else {
            return
        }

        guard let error = event.error as? CKError else {
            if status != .localOnly {
                status = .synced
            }
            return
        }

        switch error.code {
        case .quotaExceeded:
            status = .storageFull
        default:
            status = .error(error.localizedDescription)
        }
    }
}
