//
//  HapticEngine.swift
//  Arcanora
//
//  §6.8: `UIFeedbackGenerator` for standard events, Core Haptics for the shuffle pattern
//  only. A single master toggle disables everything; the system haptic setting is honored
//  for free, since `UIFeedbackGenerator`/`CHHapticEngine` already no-op when the user has
//  haptics off system-wide — there is nothing this layer needs to do for that half of the
//  contract beyond calling the standard APIs.
//
//  Haptics never substitute for a visual state change (§6.8) — every call site below has a
//  corresponding visual change already happening at that moment. This is a code-review
//  checklist item (file 04 step 8), not something enforceable at runtime.
//

import CoreHaptics
import UIKit

enum HapticEvent: Equatable {
    /// Card selection / chip tap, mood selected.
    case selection
    /// Draw commit — reveal beat 1.
    case drawCommit
    /// Card face visible — reveal beat 4, at the moment of face-visibility.
    case cardFaceVisible
    case journalSaved
    case errorAction
    /// Impact — light, twice, 90ms apart.
    case insightUnlocked
}

protocol HapticEngineProviding: AnyObject {
    func play(_ event: HapticEvent)
    /// Custom Core Haptics pattern: three transients, intensity 0.4, sharpness 0.3, at
    /// 140/340/560ms — played as one pattern, not three scheduled calls.
    func playShuffleRiffle()
}

final class HapticEngine: HapticEngineProviding {
    static let shared = HapticEngine()

    /// Settings UI itself belongs to file 18/Profile; this is only where the persisted
    /// master-toggle value lives, so every haptic call site — including ones that ship
    /// before that screen exists — already respects it.
    static let masterToggleDefaultsKey = "arcanora.haptics.masterEnabled"

    private var engine: CHHapticEngine?
    private let selectionGenerator = UISelectionFeedbackGenerator()
    private let notificationGenerator = UINotificationFeedbackGenerator()
    private let lightImpactGenerator = UIImpactFeedbackGenerator(style: .light)
    private let mediumImpactGenerator = UIImpactFeedbackGenerator(style: .medium)

    private var isMasterToggleEnabled: Bool {
        (UserDefaults.standard.object(forKey: Self.masterToggleDefaultsKey) as? Bool) ?? true
    }

    private init() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        engine = try? CHHapticEngine()
        try? engine?.start()
    }

    func play(_ event: HapticEvent) {
        guard isMasterToggleEnabled else { return }
        switch event {
        case .selection:
            selectionGenerator.selectionChanged()
        case .drawCommit:
            lightImpactGenerator.impactOccurred()
        case .cardFaceVisible:
            mediumImpactGenerator.impactOccurred()
        case .journalSaved:
            notificationGenerator.notificationOccurred(.success)
        case .errorAction:
            notificationGenerator.notificationOccurred(.error)
        case .insightUnlocked:
            lightImpactGenerator.impactOccurred()
            Task {
                try? await Task.sleep(nanoseconds: 90_000_000)
                guard !Task.isCancelled else { return }
                lightImpactGenerator.impactOccurred()
            }
        }
    }

    func playShuffleRiffle() {
        guard isMasterToggleEnabled else { return }
        guard let engine, let pattern = try? Self.shufflePattern(), let player = try? engine.makePlayer(with: pattern) else {
            fallbackShuffleRiffle()
            return
        }
        do {
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {
            fallbackShuffleRiffle()
        }
    }

    /// Devices without Core Haptics hardware (or a mid-flight engine failure) still get
    /// three approximated taps at the same offsets rather than silence.
    private func fallbackShuffleRiffle() {
        for offsetMilliseconds: UInt64 in [140, 340, 560] {
            Task {
                try? await Task.sleep(nanoseconds: offsetMilliseconds * 1_000_000)
                guard !Task.isCancelled else { return }
                lightImpactGenerator.impactOccurred(intensity: 0.4)
            }
        }
    }

    private static func shufflePattern() throws -> CHHapticPattern {
        let offsets: [TimeInterval] = [0.140, 0.340, 0.560]
        let events = offsets.map { offset in
            CHHapticEvent(
                eventType: .hapticTransient,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.4),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.3),
                ],
                relativeTime: offset
            )
        }
        return try CHHapticPattern(events: events, parameters: [])
    }
}
