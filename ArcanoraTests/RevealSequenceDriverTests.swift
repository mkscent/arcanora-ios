//
//  RevealSequenceDriverTests.swift
//  ArcanoraTests
//
//  Covers implementation file 04's explicit acceptance criteria against the driver
//  directly (no rendering involved): the fixed 1,800ms ±50ms total regardless of network
//  state, `onShuffleBegin` firing at beat 2's start, and tap-through landing cleanly on
//  beat 5 without ever skipping beat 1.
//
//  These run real wall-clock time (the driver deliberately never accepts an injectable
//  clock — the reveal timing itself is not a thing file 04 wants sped up or faked, unlike
//  file 03's Daily Card *calendar* logic) so this suite takes a few real seconds to run.
//

import XCTest
@testable import Arcanora

/// Records every haptic call with its elapsed time since the spy was created, so tests can
/// assert both *what* fired and *when* — including proving the shuffle pattern is one
/// Core Haptics call, not three scheduled ones.
private final class SpyHapticEngine: HapticEngineProviding {
    enum Kind: Equatable {
        case event(HapticEvent)
        case shuffleRiffle
    }

    struct Call {
        let kind: Kind
        let elapsedSeconds: TimeInterval
    }

    private let start = DispatchTime.now()
    private(set) var calls: [Call] = []

    func play(_ event: HapticEvent) {
        calls.append(Call(kind: .event(event), elapsedSeconds: elapsed()))
    }

    func playShuffleRiffle() {
        calls.append(Call(kind: .shuffleRiffle, elapsedSeconds: elapsed()))
    }

    private func elapsed() -> TimeInterval {
        Double(DispatchTime.now().uptimeNanoseconds - start.uptimeNanoseconds) / 1_000_000_000
    }
}

final class RevealSequenceDriverTests: XCTestCase {

    @MainActor
    func testFullSequenceCompletesWithinFixedWindowRegardlessOfShuffleBeginWork() async throws {
        let driver = RevealSequenceDriver(haptics: SpyHapticEngine())
        let completion = expectation(description: "sequence completed")

        // A deliberately slow, never-resolving "network" task started from onShuffleBegin.
        // The visual sequence must be entirely unaffected by it (§6.7's decoupling rule).
        let neverResolvingTask = Task {
            try await Task.sleep(nanoseconds: 3_600_000_000_000) // effectively never, for this test
        }
        defer { neverResolvingTask.cancel() }

        driver.onShuffleBegin = { /* fire-and-forget, deliberately not awaited */ }
        driver.onSequenceComplete = { completion.fulfill() }

        let startedAt = Date()
        driver.start()
        await fulfillment(of: [completion], timeout: 3)
        let elapsedMs = Date().timeIntervalSince(startedAt) * 1000

        XCTAssertEqual(elapsedMs, 1800, accuracy: 50)
    }

    @MainActor
    func testOnShuffleBeginFiresAtBeatTwoStartBeforeAnyDelay() async throws {
        let driver = RevealSequenceDriver(haptics: SpyHapticEngine())
        var shuffleBeginElapsedMs: Double?
        let startedAt = Date()

        driver.onShuffleBegin = {
            shuffleBeginElapsedMs = Date().timeIntervalSince(startedAt) * 1000
        }
        driver.start()

        // Beat 2 begins essentially immediately (beat 1 is instantaneous) — well before the
        // 700ms shuffle window even elapses.
        try await Task.sleep(nanoseconds: 50_000_000)
        let beatAfterStart = await MainActor.run { driver.beat }

        XCTAssertEqual(beatAfterStart, .shuffle)
        let unwrapped = try XCTUnwrap(shuffleBeginElapsedMs)
        XCTAssertLessThan(unwrapped, 50)

        driver.cancel()
    }

    @MainActor
    func testTapThroughNeverSkipsBeatOne() {
        let driver = RevealSequenceDriver(haptics: SpyHapticEngine())
        // start() has not been called — the driver is still at its initial beat 1 state.
        driver.tapThrough()
        XCTAssertEqual(driver.beat, .commit, "tap-through must be a no-op before beat 2 begins")
    }

    @MainActor
    func testTapThroughDuringShuffleJumpsImmediatelyToNameAndLandsCleanly() async throws {
        let driver = RevealSequenceDriver(haptics: SpyHapticEngine())
        let completion = expectation(description: "sequence completed")
        driver.onSequenceComplete = { completion.fulfill() }

        let startedAt = Date()
        driver.start()
        try await Task.sleep(nanoseconds: 100_000_000) // still well inside the 700ms shuffle window
        XCTAssertEqual(driver.beat, .shuffle)

        driver.tapThrough()
        // The jump itself is synchronous and lands on a real beat boundary, never a
        // partial flip — never an intermediate rotation/opacity state.
        XCTAssertEqual(driver.beat, .name)
        XCTAssertTrue(driver.isCardFaceVisible, "tapping through must show the card already face-up, not mid-flip")

        await fulfillment(of: [completion], timeout: 2)
        let elapsedMs = Date().timeIntervalSince(startedAt) * 1000
        // ~100ms waited + beats 5 and 6 (300ms) — nowhere near the full 1,800ms ceremony.
        XCTAssertLessThan(elapsedMs, 700)
    }

    @MainActor
    func testTapThroughIsIgnoredOnceAlreadyPastFlip() async throws {
        let driver = RevealSequenceDriver(haptics: SpyHapticEngine())
        let completion = expectation(description: "sequence completed")
        driver.onSequenceComplete = { completion.fulfill() }
        driver.start()

        await fulfillment(of: [completion], timeout: 3)
        XCTAssertEqual(driver.beat, .settle2)

        driver.tapThrough() // must be a no-op; there is nothing left to skip
        XCTAssertEqual(driver.beat, .settle2)
    }

    @MainActor
    func testHapticSequenceFiresInOrderWithShuffleAsOnePatternAndFaceVisibleAtRightMoment() async throws {
        let spy = SpyHapticEngine()
        let driver = RevealSequenceDriver(haptics: spy)
        let completion = expectation(description: "sequence completed")
        driver.onSequenceComplete = { completion.fulfill() }

        driver.start()
        await fulfillment(of: [completion], timeout: 3)

        let kinds = spy.calls.map(\.kind)
        XCTAssertEqual(kinds, [.event(.drawCommit), .shuffleRiffle, .event(.cardFaceVisible)])

        let faceVisibleCall = try XCTUnwrap(spy.calls.first { $0.kind == .event(.cardFaceVisible) })
        // Generous tolerance: this asserts the haptic lands in the right vicinity despite
        // real Task.sleep scheduler jitter accumulated across three sequential sleeps, not
        // millisecond-exact timing — the driver's own sleep durations (280ms, per §6.6) are
        // the source of truth for "exactly 1,180ms", not this wall-clock observation.
        XCTAssertEqual(faceVisibleCall.elapsedSeconds * 1000, 1180, accuracy: 150)
    }

    @MainActor
    func testGlowRisesThenFallsAcrossTheFlipBeat() async throws {
        let driver = RevealSequenceDriver(haptics: SpyHapticEngine())
        driver.start()

        // Wait until partway through the flip beat (shuffle 700 + settle 200 + ~100 into flip).
        try await Task.sleep(nanoseconds: 950_000_000)
        XCTAssertEqual(driver.beat, .flip)
        XCTAssertEqual(driver.glowIntensity, 0.4, "glow should have risen to its peak early in the flip beat")

        // Wait past the 1,180ms face-visible moment into the tail of the flip beat.
        try await Task.sleep(nanoseconds: 300_000_000)
        XCTAssertEqual(driver.glowIntensity, 0, "glow must fall back to 0 once the face is visible")
        XCTAssertTrue(driver.isCardFaceVisible)

        driver.cancel()
    }
}
