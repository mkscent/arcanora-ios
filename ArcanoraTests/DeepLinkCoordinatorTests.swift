//
//  DeepLinkCoordinatorTests.swift
//  ArcanoraTests
//
//  Covers implementation file 20 step 2's widget deep link: `arcanora://daily-card` and
//  `arcanora://paywall` parse to the right case, anything else is deliberately ignored,
//  and `consumePendingDeepLink()` clears the pending value so the same link can't
//  re-trigger navigation on an unrelated view update.
//

import XCTest
@testable import Arcanora

@MainActor
final class DeepLinkCoordinatorTests: XCTestCase {
    func testDailyCardURLParsesCorrectly() throws {
        let url = try XCTUnwrap(URL(string: "arcanora://daily-card"))
        XCTAssertEqual(DeepLinkCoordinator.deepLink(for: url), .dailyCard)
    }

    func testPaywallURLParsesCorrectly() throws {
        let url = try XCTUnwrap(URL(string: "arcanora://paywall"))
        XCTAssertEqual(DeepLinkCoordinator.deepLink(for: url), .paywall)
    }

    func testUnknownSchemeOrHostIsIgnored() throws {
        XCTAssertNil(DeepLinkCoordinator.deepLink(for: try XCTUnwrap(URL(string: "https://example.com/daily-card"))))
        XCTAssertNil(DeepLinkCoordinator.deepLink(for: try XCTUnwrap(URL(string: "arcanora://something-else"))))
    }

    func testConsumingThePendingDeepLinkClearsIt() throws {
        let coordinator = DeepLinkCoordinator()
        coordinator.handle(try XCTUnwrap(URL(string: "arcanora://daily-card")))
        XCTAssertEqual(coordinator.pendingDeepLink, .dailyCard)

        XCTAssertEqual(coordinator.consumePendingDeepLink(), .dailyCard)
        XCTAssertNil(coordinator.pendingDeepLink)
        XCTAssertNil(coordinator.consumePendingDeepLink(), "nothing left to consume the second time")
    }
}
