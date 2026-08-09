//
//  ReadingFlowEntitlementGateTests.swift
//  ArcanoraTests
//
//  §13.2 (reading limits) and §9.4 (AI limits): free tier stops before drawing/opening a
//  follow-up and names the specific limit; premium bypasses every check.
//

import CoreData
import XCTest
@testable import Arcanora

private final class FakeReadingRepository: ReadingRepository {
    var oneCardWeeklyCount = 0
    var threeCardWeeklyCount = 0
    var lifetimeAICount = 0
    var weeklyAICount = 0

    func readingCount(cardCount: Int, isDailyCard: Bool, drawnOnOrAfter: Date?) throws -> Int {
        guard !isDailyCard else { return 0 }
        switch cardCount {
        case 1: return oneCardWeeklyCount
        case 3: return threeCardWeeklyCount
        default: return 0
        }
    }

    func aiInterpretationCount(drawnOnOrAfter: Date?) throws -> Int {
        drawnOnOrAfter == nil ? lifetimeAICount : weeklyAICount
    }

    func createReading(
        spread: Spread, deck: Deck, question: String?, category: String?, isDailyCard: Bool,
        readingLocalDate: String?, reversalsEnabled: Bool, drawnCards: [DrawnCard], isSeededCard: Bool
    ) throws -> Reading {
        fatalError("not used by ReadingFlowEntitlementGateTests")
    }

    func reading(id: UUID) throws -> Reading? { nil }
    func dailyCard(localDate: String) throws -> Reading? { nil }
    func latestDailyCard() throws -> Reading? { nil }
    func recentReadings(limit: Int) throws -> [Reading] { [] }
    func readingsForAnalysis() throws -> [Reading] { [] }
    func nextSequenceNumber() throws -> Int64 { 1 }
    func totalReadingCount() throws -> Int { 0 }

    func addClarificationCard(to reading: Reading, card: Card, isReversed: Bool) throws -> ReadingCard {
        fatalError("not used by ReadingFlowEntitlementGateTests")
    }
}

private final class FakeSubscriptionStatus: SubscriptionStatusProviding {
    var premium = false
    func isPremium() throws -> Bool { premium }
}

final class ReadingFlowEntitlementGateTests: XCTestCase {
    private var repository: FakeReadingRepository!
    private var subscription: FakeSubscriptionStatus!
    private var gate: ReadingFlowEntitlementGate!
    private var controller: PersistenceController!

    override func setUpWithError() throws {
        repository = FakeReadingRepository()
        subscription = FakeSubscriptionStatus()
        gate = ReadingFlowEntitlementGate(readingRepository: repository, subscriptionStatus: subscription)
        controller = .inMemory
    }

    private func makeReading(sequenceNumber: Int64) -> Reading {
        let reading = Reading(context: controller.container.viewContext)
        reading.sequenceNumber = sequenceNumber
        return reading
    }

    func testDailyCardIsAlwaysAllowedRegardlessOfUsage() throws {
        repository.oneCardWeeklyCount = 999
        XCTAssertEqual(try gate.checkSpreadAllowance(cardCount: 1, isDailyCard: true), .allowed)
    }

    func testOneCardAllowedUnderThreePerWeekThenBlocked() throws {
        repository.oneCardWeeklyCount = 2
        XCTAssertEqual(try gate.checkSpreadAllowance(cardCount: 1, isDailyCard: false), .allowed)

        repository.oneCardWeeklyCount = 3
        XCTAssertEqual(
            try gate.checkSpreadAllowance(cardCount: 1, isDailyCard: false),
            .limitReached(message: "You've used this week's three one-card readings.")
        )
    }

    func testThreeCardAllowedUnderOnePerWeekThenBlocked() throws {
        repository.threeCardWeeklyCount = 0
        XCTAssertEqual(try gate.checkSpreadAllowance(cardCount: 3, isDailyCard: false), .allowed)

        repository.threeCardWeeklyCount = 1
        XCTAssertEqual(
            try gate.checkSpreadAllowance(cardCount: 3, isDailyCard: false),
            .limitReached(message: "You've used this week's three-card reading.")
        )
    }

    func testPremiumBypassesSpreadLimits() throws {
        subscription.premium = true
        repository.oneCardWeeklyCount = 999
        repository.threeCardWeeklyCount = 999
        XCTAssertEqual(try gate.checkSpreadAllowance(cardCount: 1, isDailyCard: false), .allowed)
        XCTAssertEqual(try gate.checkSpreadAllowance(cardCount: 3, isDailyCard: false), .allowed)
    }

    func testAIInterpretationAllowedUnderThreeLifetime() throws {
        repository.lifetimeAICount = 2
        XCTAssertEqual(try gate.checkAIInterpretationAllowance(), .allowed)
    }

    func testAIInterpretationAfterLifetimeExhaustedFallsBackToWeeklyAllowance() throws {
        repository.lifetimeAICount = 3
        repository.weeklyAICount = 0
        XCTAssertEqual(try gate.checkAIInterpretationAllowance(), .allowed)

        repository.weeklyAICount = 1
        XCTAssertEqual(
            try gate.checkAIInterpretationAllowance(),
            .limitReached(message: "You've used this week's free AI interpretation.")
        )
    }

    func testPremiumBypassesAIInterpretationLimit() throws {
        subscription.premium = true
        repository.lifetimeAICount = 999
        repository.weeklyAICount = 999
        XCTAssertEqual(try gate.checkAIInterpretationAllowance(), .allowed)
    }

    func testFollowUpAllowedOnlyOnFirstReadingForFreeTier() throws {
        let firstReading = makeReading(sequenceNumber: 1)
        XCTAssertEqual(try gate.checkFollowUpAllowance(for: firstReading), .allowed)

        let laterReading = makeReading(sequenceNumber: 2)
        let result = try gate.checkFollowUpAllowance(for: laterReading)
        guard case .limitReached = result else {
            return XCTFail("follow-up must be blocked after the first reading for free users")
        }
    }

    func testPremiumBypassesFollowUpLimit() throws {
        subscription.premium = true
        let laterReading = makeReading(sequenceNumber: 42)
        XCTAssertEqual(try gate.checkFollowUpAllowance(for: laterReading), .allowed)
    }
}
