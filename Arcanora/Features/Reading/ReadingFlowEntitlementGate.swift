//
//  ReadingFlowEntitlementGate.swift
//  Arcanora
//
//  §13.2 (free-tier reading limits) and §9.4 (free-tier AI limits). File 16 owns the
//  paywall UI and the subscription system itself; this file owns only the trigger point
//  and the check, per implementation file 05's scope — stop the flow before drawing (or
//  before opening a follow-up) and name the specific limit hit, never a generic upsell.
//

import Foundation

enum ReadingAllowanceResult: Equatable {
    case allowed
    case limitReached(message: String)
}

struct ReadingFlowEntitlementGate {
    private let readingRepository: ReadingRepository
    private let subscriptionStatus: SubscriptionStatusProviding
    private let now: () -> Date

    init(
        readingRepository: ReadingRepository,
        subscriptionStatus: SubscriptionStatusProviding,
        now: @escaping () -> Date = Date.init
    ) {
        self.readingRepository = readingRepository
        self.subscriptionStatus = subscriptionStatus
        self.now = now
    }

    private var oneWeekAgo: Date {
        Calendar.current.date(byAdding: .day, value: -7, to: now()) ?? now()
    }

    /// Daily Card is unlimited, forever (§13.2) — it never reaches this gate's counting
    /// logic at all. One-card and three-card readings are capped for free users.
    func checkSpreadAllowance(cardCount: Int, isDailyCard: Bool) throws -> ReadingAllowanceResult {
        guard !isDailyCard else { return .allowed }
        guard try !subscriptionStatus.isPremium() else { return .allowed }

        switch cardCount {
        case 1:
            let count = try readingRepository.readingCount(cardCount: 1, isDailyCard: false, drawnOnOrAfter: oneWeekAgo)
            return count >= 3
                ? .limitReached(message: "You've used this week's three one-card readings.")
                : .allowed
        case 3:
            let count = try readingRepository.readingCount(cardCount: 3, isDailyCard: false, drawnOnOrAfter: oneWeekAgo)
            return count >= 1
                ? .limitReached(message: "You've used this week's three-card reading.")
                : .allowed
        default:
            // Advanced/custom spread sizes are V1.1/all-premium (§13.2); nothing in P0
            // draws a spread outside 1 or 3 cards, so there is no free-tier count for them.
            return .allowed
        }
    }

    /// 3 lifetime AI interpretations, then 1 per week (§9.4).
    func checkAIInterpretationAllowance() throws -> ReadingAllowanceResult {
        guard try !subscriptionStatus.isPremium() else { return .allowed }

        let lifetimeCount = try readingRepository.aiInterpretationCount(drawnOnOrAfter: nil)
        guard lifetimeCount >= 3 else { return .allowed }

        let weeklyCount = try readingRepository.aiInterpretationCount(drawnOnOrAfter: oneWeekAgo)
        return weeklyCount >= 1
            ? .limitReached(message: "You've used this week's free AI interpretation.")
            : .allowed
    }

    /// Free tier gets AI follow-up conversation during their first reading only (§13.2);
    /// every reading after that is premium-only regardless of the interpretation allowance
    /// above.
    func checkFollowUpAllowance(for reading: Reading) throws -> ReadingAllowanceResult {
        guard try !subscriptionStatus.isPremium() else { return .allowed }
        return reading.sequenceNumber == 1
            ? .allowed
            : .limitReached(message: "Follow-up conversation is free on your first reading — upgrade for unlimited follow-ups.")
    }
}
