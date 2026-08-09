//
//  EntitlementGateTests.swift
//  ArcanoraTests
//
//  Covers implementation file 16 step 1's capability matrix: journal entries always
//  allowed, the 30-day free-tier history window, export/advanced-spread/deck/insights/
//  reflection/widget gating, and — the acceptance criterion this suite exists to prove —
//  that the encyclopedia (file 14) has no way to reach a gating check from this file at
//  all, because its view models never take an `EntitlementGate` dependency in the first
//  place.
//

import CoreData
import XCTest
@testable import Arcanora

private final class FakeSubscriptionStatus: SubscriptionStatusProviding {
    var premium = false
    func isPremium() throws -> Bool { premium }
}

@MainActor
final class EntitlementGateTests: XCTestCase {
    private var controller: PersistenceController!
    private var context: NSManagedObjectContext!
    private var readingRepository: ReadingRepository!
    private var subscriptionStatus: FakeSubscriptionStatus!

    override func setUpWithError() throws {
        controller = .inMemory
        context = controller.container.viewContext
        UserDefaults.standard.removeObject(forKey: "arcanora.content.loadedContentVersion")
        try ContentLoader(context: context).loadBundledContentIfNeeded()

        readingRepository = CoreDataReadingRepository(context: context)
        subscriptionStatus = FakeSubscriptionStatus()
    }

    private func makeGate(now: @escaping () -> Date = Date.init) -> EntitlementGate {
        EntitlementGate(readingRepository: readingRepository, subscriptionStatus: subscriptionStatus, now: now)
    }

    // MARK: - Journal

    func testJournalEntryAllowanceIsAlwaysAllowedOnEitherTier() {
        let gate = makeGate()
        XCTAssertEqual(gate.checkJournalEntryAllowance(), .allowed)
        subscriptionStatus.premium = true
        XCTAssertEqual(gate.checkJournalEntryAllowance(), .allowed)
    }

    func testJournalHistoryVisibilityIsThirtyDaysFreeUnlimitedPremium() throws {
        let now = Date()
        let gate = makeGate(now: { now })

        let recent = now.addingTimeInterval(-10 * 24 * 60 * 60)
        let old = now.addingTimeInterval(-40 * 24 * 60 * 60)

        XCTAssertTrue(try gate.isJournalHistoryVisible(entryDate: recent))
        XCTAssertFalse(try gate.isJournalHistoryVisible(entryDate: old), "free tier: older than 30 days must be locked")

        subscriptionStatus.premium = true
        XCTAssertTrue(try gate.isJournalHistoryVisible(entryDate: old), "premium: no history limit")
    }

    // MARK: - Export

    func testExportAllowanceIsPremiumOnly() throws {
        let gate = makeGate()
        guard case .limitReached = try gate.checkExportAllowance() else {
            return XCTFail("expected export to be blocked on free tier")
        }
        subscriptionStatus.premium = true
        XCTAssertEqual(try gate.checkExportAllowance(), .allowed)
    }

    // MARK: - Share export (file 20 step 7)

    func testShareExportAllowanceIsPremiumOnly() throws {
        let gate = makeGate()
        guard case .limitReached = try gate.checkShareExportAllowance() else {
            return XCTFail("expected share export to be blocked on free tier")
        }
        subscriptionStatus.premium = true
        XCTAssertEqual(try gate.checkShareExportAllowance(), .allowed)
    }

    // MARK: - V1.1/V1.2 stubs — all premium-only

    func testUnbuiltPremiumFeaturesAreGatedConsistently() throws {
        let gate = makeGate()
        let checks: [() throws -> ReadingAllowanceResult] = [
            gate.checkAdvancedSpreadAllowance,
            gate.checkAdditionalDeckAllowance,
            gate.checkPatternInsightsAllowance,
            gate.checkMonthlyReflectionAllowance,
            gate.checkWidgetAllowance,
        ]
        for check in checks {
            guard case .limitReached = try check() else {
                return XCTFail("expected a not-yet-built premium feature to be gated on free tier")
            }
        }

        subscriptionStatus.premium = true
        for check in checks {
            XCTAssertEqual(try check(), .allowed)
        }
    }

    // MARK: - Cloud sync capability (documented as unenforced — see EntitlementGate's doc comment)

    func testCloudSyncEntitlementReflectsTierAsACapabilityCheck() throws {
        let gate = makeGate()
        XCTAssertFalse(try gate.isCloudSyncEntitled())
        subscriptionStatus.premium = true
        XCTAssertTrue(try gate.isCloudSyncEntitled())
    }

    // MARK: - Reading flow delegation (logic itself is exhaustively covered by ReadingFlowEntitlementGateTests)

    func testReadingFlowChecksDelegateCorrectly() throws {
        let gate = makeGate()
        XCTAssertEqual(try gate.checkSpreadAllowance(cardCount: 1, isDailyCard: true), .allowed, "Daily Card is always allowed regardless of tier")
    }

    // MARK: - Encyclopedia never reaches this type (§13.2 — file 14 must not check this gate)

    func testEncyclopediaFullAccessRequiresNoEntitlementDependencyAtAll() throws {
        // `EncyclopediaViewModel`/`CardDetailViewModel` (file 14) take a `ContentRepository`
        // and, for favourites, a `CardFavouriteRepository` — never an `EntitlementGate` or
        // `SubscriptionStatusProviding`. There is structurally no tier this test could set
        // to observe a difference, which *is* the proof: every card and every section of
        // every card's detail renders identically regardless of subscription state,
        // because nothing in file 14 can even ask what that state is.
        let contentRepository = CoreDataContentRepository(context: context)
        let deck = try XCTUnwrap(try contentRepository.defaultDeck())

        let viewModel = EncyclopediaViewModel(deck: deck, contentRepository: contentRepository)
        viewModel.load()

        XCTAssertEqual(viewModel.majorArcanaCards.count, 22)
        XCTAssertEqual(viewModel.suits.count, 4)
    }
}
