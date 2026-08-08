//
//  SubscriptionStatusProviding.swift
//  Arcanora
//
//  File 16 owns the actual StoreKit/RevenueCat entitlement system and every write to
//  `Subscription` (file 01). This is only a read-only reflection of `Subscription.tier`,
//  scoped to what the reading flow's trigger points (file 05) need. It keeps working
//  unchanged once file 16 starts writing real tiers — nothing here is a stand-in value.
//

import Foundation

protocol SubscriptionStatusProviding {
    func isPremium() throws -> Bool
}

final class CoreDataSubscriptionStatusProvider: SubscriptionStatusProviding {
    private let userRepository: UserRepository

    init(userRepository: UserRepository) {
        self.userRepository = userRepository
    }

    func isPremium() throws -> Bool {
        try userRepository.currentUser().subscription?.tier == "premium"
    }
}
