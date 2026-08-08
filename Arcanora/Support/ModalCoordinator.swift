//
//  ModalCoordinator.swift
//  Arcanora
//
//  §6.12's anti-pattern: never stack two modals. No app-wide instance of this exists yet
//  (there's no shared app-level coordinator anywhere in the codebase today) — this is
//  scoped to file 12's own requirement, that the AI conversation sheet and the reading
//  flow's paywall trigger can never present concurrently, both of which originate from
//  `ReadingFlowView`. Generic enough for other features to adopt the same instance later,
//  but adopting it everywhere a sheet is presented is a larger retrofit outside this file.
//

import Combine
import Foundation

enum ModalToken: Equatable {
    case aiConversation
    case paywall
    case other(String)
}

@MainActor
final class ModalCoordinator: ObservableObject {
    @Published private(set) var activeModal: ModalToken?

    var isAnyModalActive: Bool { activeModal != nil }

    /// Returns `false` (and presents nothing) if another modal already holds the slot —
    /// callers must check the result rather than presenting unconditionally.
    @discardableResult
    func present(_ token: ModalToken) -> Bool {
        guard activeModal == nil else { return false }
        activeModal = token
        return true
    }

    /// A no-op if `token` isn't the one currently active, so a stale dismiss (e.g. from a
    /// view that already lost the race) can never clear a different modal's slot.
    func dismiss(_ token: ModalToken) {
        guard activeModal == token else { return }
        activeModal = nil
    }
}
