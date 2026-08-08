//
//  NetworkStatusMonitor.swift
//  Arcanora
//
//  §6.5/§16.5: AI entry points render disabled with the reason stated when offline, never
//  hidden. Not data-layer specific — kept alongside other cross-cutting support code
//  rather than under Data/, since files beyond the reading flow (AI layer, journal sync
//  indicator) will need the same signal.
//

import Combine
import Network

protocol NetworkStatusProviding: AnyObject {
    var isConnected: Bool { get }
}

@MainActor
final class NetworkStatusMonitor: NetworkStatusProviding, ObservableObject {
    @Published private(set) var isConnected = true

    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "arcanora.network-status-monitor")

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let connected = path.status == .satisfied
            Task { @MainActor in
                self?.isConnected = connected
            }
        }
    }

    func beginMonitoring() {
        monitor.start(queue: queue)
    }

    deinit {
        monitor.cancel()
    }
}
