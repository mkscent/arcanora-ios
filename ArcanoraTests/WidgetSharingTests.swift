//
//  WidgetSharingTests.swift
//  ArcanoraTests
//
//  Covers implementation file 20 step 3's shared cache: the plain-Codable round trip
//  always runs (no App Group container needed for this part); the actual App Group
//  container read/write is exercised too, but skips rather than fails if this test
//  environment doesn't have that entitlement resolved (e.g. a bare `xcodebuild test`
//  invocation without a signed-in Apple ID) — that's an environment fact, not a bug in
//  the code under test.
//

import XCTest
@testable import Arcanora

final class WidgetSharingTests: XCTestCase {
    func testSnapshotEncodesAndDecodesLosslessly() throws {
        let snapshot = DailyCardWidgetSnapshot(
            isDrawn: true, cardName: "The Hermit", isReversed: true,
            traditionalMeaningSnippet: "Introspection and solitary searching.",
            isPremium: true, updatedAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let data = try encoder.encode(snapshot)
        let decoded = try decoder.decode(DailyCardWidgetSnapshot.self, from: data)

        XCTAssertEqual(decoded, snapshot)
    }

    func testUndrawnSnapshotIsTheDefaultForAFreshInstall() {
        XCTAssertFalse(DailyCardWidgetSnapshot.undrawn.isDrawn)
        XCTAssertFalse(DailyCardWidgetSnapshot.undrawn.isPremium)
        XCTAssertNil(DailyCardWidgetSnapshot.undrawn.cardName)
    }

    func testAppGroupContainerRoundTripWhenTheEntitlementIsResolvable() throws {
        guard WidgetSharing.containerURL != nil else {
            throw XCTSkip("App Group container isn't resolvable in this test environment — needs the real entitlement/provisioning this repo's App Group TODO calls out.")
        }

        let snapshot = DailyCardWidgetSnapshot(
            isDrawn: true, cardName: "The Star", isReversed: false,
            traditionalMeaningSnippet: "Hope renewed.", isPremium: false, updatedAt: Date()
        )
        WidgetSharing.writeSnapshot(snapshot)
        let readBack = WidgetSharing.readSnapshot()

        XCTAssertEqual(readBack.cardName, snapshot.cardName)
        XCTAssertEqual(readBack.isDrawn, snapshot.isDrawn)
    }
}
