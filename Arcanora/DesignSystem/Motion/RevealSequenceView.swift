//
//  RevealSequenceView.swift
//  Arcanora
//
//  The product's signature moment (§6.6): a fixed 1,800ms ±50ms beat-by-beat reveal that
//  never waits on the network. `onShuffleBegin` fires at beat 2's start — before the user
//  has seen anything — which is where file 05/08 fires the AI request (§6.7's decoupling
//  rule). This file only exposes that hook point; it never calls the network itself.
//
//  This view reveals one card. A multi-card spread's sequencing across cards is file 05's
//  concern (the reading flow), not this component's.
//
//  Motion rule (§6.6): never animate the same element twice in one transition — no element
//  both moves, scales, and fades except the card itself during the flip.
//

import Combine
import SwiftUI

enum RevealBeat: Equatable {
    case commit
    case shuffle
    case settle
    case flip
    case name
    case settle2
}

/// Drives the beat sequence on a single internal timer/animation chain (one sequential
/// `Task`, not scattered `DispatchQueue.asyncAfter` calls), so tap-through has exactly one
/// place to cancel and resume from. Independent of SwiftUI rendering — fully unit-testable.
@MainActor
final class RevealSequenceDriver: ObservableObject {
    @Published private(set) var beat: RevealBeat = .commit
    /// True from the moment of face-visibility (the same instant the medium-impact haptic
    /// fires) — drives both the full-motion flip and the Reduce Motion cross-fade, so the
    /// two paths land on the identical moment regardless of which is rendering.
    @Published private(set) var isCardFaceVisible = false
    /// Rises to 0.4 then falls to 0 across the flip beat in the full-motion path. The
    /// Reduce Motion path ignores the intermediate value and renders a flat 200ms bloom
    /// instead (§6.6) — it only reads `isCardFaceVisible`.
    @Published private(set) var glowIntensity: Double = 0

    private let haptics: HapticEngineProviding
    private var task: Task<Void, Never>?
    private var sequenceStart = DispatchTime.now()

    var onShuffleBegin: (() -> Void)?
    var onSequenceComplete: (() -> Void)?

    init(haptics: HapticEngineProviding = HapticEngine.shared) {
        self.haptics = haptics
    }

    func start() {
        task?.cancel()
        beat = .commit
        isCardFaceVisible = false
        glowIntensity = 0
        sequenceStart = .now()
        task = Task { [weak self] in await self?.runFullSequence() }
    }

    /// A tap during beats 2–4 immediately completes the flip and jumps to beat 5. Beat 1
    /// can never be skipped — this guard simply does nothing before beat 2 begins — and
    /// the jump always lands cleanly on a beat boundary, never an intermediate state.
    func tapThrough() {
        guard beat == .shuffle || beat == .settle || beat == .flip else { return }
        task?.cancel()
        // Landing on the beat 5 boundary is synchronous and immediate — it must not wait
        // for the replacement Task to be scheduled, or an observer reading `beat` right
        // after this call could still see the old, skipped beat.
        beat = .name
        isCardFaceVisible = true
        glowIntensity = 0
        task = Task { [weak self] in await self?.finishFromName() }
    }

    func cancel() {
        task?.cancel()
    }

    private func runFullSequence() async {
        // Beat 1 — Commit (0ms). Instantaneous: the button fade/background dim are the
        // caller's own view-level animations, not this driver's concern.
        haptics.play(.drawCommit)

        // Beat 2 — Shuffle (0–700ms). The AI request fires here, before the user has seen
        // anything (§6.7).
        beat = .shuffle
        onShuffleBegin?()
        haptics.playShuffleRiffle()
        guard await sleepUntil(elapsedMs: 700) else { return }

        // Beat 3 — Settle (700–900ms).
        beat = .settle
        guard await sleepUntil(elapsedMs: 900) else { return }

        // Beat 4 — Flip (900–1,500ms). Glow rises at beat start, peaks and the face
        // becomes visible at 1,180ms (haptic fires at exactly that moment), then falls to
        // 0 by 1,500ms.
        beat = .flip
        glowIntensity = 0.4
        guard await sleepUntil(elapsedMs: 1180) else { return }
        haptics.play(.cardFaceVisible)
        isCardFaceVisible = true
        glowIntensity = 0
        guard await sleepUntil(elapsedMs: 1500) else { return }

        // Beat 5 — Name (1,500–1,700ms).
        beat = .name
        guard await sleepUntil(elapsedMs: 1700) else { return }

        // Beat 6 — Settle (1,700–1,800ms).
        beat = .settle2
        guard await sleepUntil(elapsedMs: 1800) else { return }

        onSequenceComplete?()
    }

    /// Beats 5 and 6 after a tap-through are timed relative to the tap, not to the
    /// original (now-abandoned) 1,500/1,700/1,800ms schedule — tap-through means the user
    /// chose to skip ahead, so there is no "original" absolute deadline left to honor.
    private func finishFromName() async {
        guard await sleep(ms: 200) else { return }
        beat = .settle2
        guard await sleep(ms: 100) else { return }
        onSequenceComplete?()
    }

    /// Sleeps only as long as needed to reach `elapsedMs` since `sequenceStart`, rather
    /// than sleeping each segment's nominal duration in sequence — self-corrects against
    /// scheduler drift instead of compounding it across six sequential awaits, which is
    /// what keeps the total within the ±50ms budget (§6.6) under real-world jitter.
    private func sleepUntil(elapsedMs: UInt64) async -> Bool {
        let targetNanos = sequenceStart.uptimeNanoseconds + elapsedMs * 1_000_000
        let nowNanos = DispatchTime.now().uptimeNanoseconds
        if targetNanos > nowNanos {
            do {
                try await Task.sleep(nanoseconds: targetNanos - nowNanos)
            } catch {
                return false
            }
        }
        return !Task.isCancelled
    }

    /// Returns `false` if cancelled mid-sleep (e.g. a tap-through interrupted this exact
    /// chain), in which case the caller must stop immediately rather than continue.
    private func sleep(ms: UInt64) async -> Bool {
        do {
            try await Task.sleep(nanoseconds: ms * 1_000_000)
        } catch {
            return false
        }
        return !Task.isCancelled
    }
}

struct RevealSequenceView: View {
    struct CardContent {
        let artwork: Image
        let name: String
        let isReversed: Bool
        let traditionalMeaning: String
        /// §6.11/file 19: the P0 written artwork description, read as the VoiceOver value
        /// following the name/orientation label. `nil` only if content failed to load —
        /// the reveal still renders, just without that one value.
        let artworkDescription: String?

        init(artwork: Image, name: String, isReversed: Bool, traditionalMeaning: String, artworkDescription: String? = nil) {
            self.artwork = artwork
            self.name = name
            self.isReversed = isReversed
            self.traditionalMeaning = traditionalMeaning
            self.artworkDescription = artworkDescription
        }
    }

    let content: CardContent
    var onReflectTapped: (() -> Void)?

    @StateObject private var driver: RevealSequenceDriver
    @State private var isReduceMotionEnabled = UIAccessibility.isReduceMotionEnabled
    @State private var isGlowBloomVisible = false
    // §6.11/file 19: "the reveal screen switches to a scrolling layout at accessibility
    // sizes" — an explicit PRD requirement, not an incidental consequence of Dynamic Type.
    // At AX1–AX3 the fixed layout below is never at risk of overflow (name + traditional
    // meaning + one button comfortably fit); only accessibility-range sizes switch modes.
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(
        content: CardContent,
        onShuffleBegin: @escaping () -> Void,
        onReflectTapped: (() -> Void)? = nil,
        onSequenceComplete: (() -> Void)? = nil,
        haptics: HapticEngineProviding = HapticEngine.shared
    ) {
        self.content = content
        self.onReflectTapped = onReflectTapped
        let driver = RevealSequenceDriver(haptics: haptics)
        driver.onShuffleBegin = onShuffleBegin
        driver.onSequenceComplete = onSequenceComplete
        _driver = StateObject(wrappedValue: driver)
    }

    var body: some View {
        ZStack {
            Color.surfaceVoid
                .opacity(driver.beat == .commit ? 0.92 : 1)
                .ignoresSafeArea()
                .animation(Motion.quick, value: driver.beat == .commit)

            if dynamicTypeSize.isAccessibilitySize {
                ScrollView {
                    revealForeground
                        .padding(.vertical, Spacing.space24)
                        .frame(maxWidth: .infinity)
                }
            } else {
                revealForeground
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { driver.tapThrough() }
        .onAppear {
            isReduceMotionEnabled = UIAccessibility.isReduceMotionEnabled
            driver.start()
        }
        .onDisappear { driver.cancel() }
        .onChange(of: driver.isCardFaceVisible) { _, isVisible in
            guard isReduceMotionEnabled else { return }
            runReduceMotionGlowBloom(triggeredBy: isVisible)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIAccessibility.reduceMotionStatusDidChangeNotification)) { _ in
            isReduceMotionEnabled = UIAccessibility.isReduceMotionEnabled
        }
        // Beats 1–4 never steal VoiceOver focus or announce anything — only the name and
        // final settle beats expose accessible content, and only once they're on screen.
        .accessibilityElement(children: (driver.beat == .name || driver.beat == .settle2) ? .contain : .ignore)
    }

    private var revealForeground: some View {
        ZStack {
            cardStage

            if driver.beat == .name || driver.beat == .settle2 {
                revealedContent
                    .transition(.opacity)
            }
        }
    }

    @ViewBuilder
    private var cardStage: some View {
        switch driver.beat {
        case .commit, .shuffle:
            if isReduceMotionEnabled {
                CardBackView()
                    .frame(maxWidth: 220)
            } else {
                shuffleStack
            }
        case .settle, .flip:
            if isReduceMotionEnabled {
                reduceMotionCard
            } else {
                fullMotionFlipCard
            }
        case .name, .settle2:
            CardFaceView(artwork: content.artwork, isReversed: content.isReversed)
                .frame(maxWidth: 220)
        }
    }

    // MARK: - Full motion

    private var shuffleStack: some View {
        ZStack {
            ForEach(0..<6, id: \.self) { index in
                CardBackView()
                    .frame(maxWidth: 220)
                    .rotationEffect(.degrees(Self.riffleRotation(for: index)))
                    .offset(x: Self.riffleOffset(for: index).x, y: Self.riffleOffset(for: index).y)
                    .zIndex(Double(6 - index))
            }
        }
        // Loose, physical riffle — a gentle continuous wiggle, not a mechanical repeat.
        .rotationEffect(.degrees(driver.beat == .shuffle ? 1.5 : 0))
        .animation(
            driver.beat == .shuffle
                ? .easeInOut(duration: 0.18).repeatForever(autoreverses: true)
                : Motion.quick,
            value: driver.beat
        )
    }

    private var fullMotionFlipCard: some View {
        ZStack {
            CardBackView()
                .frame(maxWidth: 220)
                .rotation3DEffect(.degrees(driver.isCardFaceVisible ? -90 : 0), axis: (x: 0, y: 1, z: 0))
                .opacity(driver.isCardFaceVisible ? 0 : 1)

            CardFaceView(artwork: content.artwork, isReversed: content.isReversed)
                .frame(maxWidth: 220)
                .rotation3DEffect(.degrees(driver.isCardFaceVisible ? 0 : 90), axis: (x: 0, y: 1, z: 0))
                .opacity(driver.isCardFaceVisible ? 1 : 0)

            RadialGradient(
                colors: [Color.accentGold.opacity(driver.glowIntensity), Color.accentGold.opacity(0)],
                center: .center,
                startRadius: 0,
                endRadius: 220
            )
            .allowsHitTesting(false)
            .frame(maxWidth: 320, maxHeight: 320)
        }
        .animation(Motion.ritual, value: driver.isCardFaceVisible)
        .animation(.easeInOut(duration: 0.3), value: driver.glowIntensity)
    }

    // MARK: - Reduce Motion

    private var reduceMotionCard: some View {
        ZStack {
            if driver.isCardFaceVisible {
                CardFaceView(artwork: content.artwork, isReversed: content.isReversed)
                    .frame(maxWidth: 220)
                    .transition(.opacity)
            } else {
                CardBackView()
                    .frame(maxWidth: 220)
                    .transition(.opacity)
            }

            Color.accentGold
                .opacity(isGlowBloomVisible ? 0.4 : 0)
                .blendMode(.plusLighter)
                .allowsHitTesting(false)
                .frame(maxWidth: 220)
                .clipShape(RoundedRectangle(cornerRadius: Geometry.cardRadius, style: .continuous))
        }
        // The same haptics fire at the same relative beats — only the visual differs, per
        // §6.6: a 300ms cross-fade rather than a 3D flip.
        .animation(.easeInOut(duration: 0.3), value: driver.isCardFaceVisible)
    }

    private func runReduceMotionGlowBloom(triggeredBy isVisible: Bool) {
        guard isVisible else { return }
        withAnimation(.easeInOut(duration: 0.2)) {
            isGlowBloomVisible = true
        }
        Task {
            try? await Task.sleep(nanoseconds: 200_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.2)) {
                isGlowBloomVisible = false
            }
        }
    }

    // MARK: - Name / final settle

    private var revealedContent: some View {
        VStack(spacing: Spacing.space16) {
            Text(content.name)
                .font(.ritual)
                .foregroundStyle(Color.textPrimary)
                .multilineTextAlignment(.center)
                // 12pt upward rise, beat 5.
                .offset(y: driver.beat == .name || driver.beat == .settle2 ? 0 : 12)

            if content.isReversed {
                Text("Reversed")
                    .overlineStyle()
                    .foregroundStyle(Color.accentBurgundy)
            }

            if driver.beat == .settle2 {
                VStack(spacing: Spacing.space24) {
                    InterpretationBlockShell {
                        Text(content.traditionalMeaning)
                    }

                    if let onReflectTapped {
                        SecondaryButton(title: "Reflect", action: onReflectTapped)
                    }
                }
                .transition(.opacity)
            }
        }
        .padding(.horizontal, Spacing.ritualMargin)
        // The single accessibility element for the whole reveal — `CardFaceView` above
        // stays `accessibilityHidden` (no `name` passed) specifically to avoid this being
        // announced twice. §6.11: label reads "{name}, reversed", value carries the P0
        // artwork description that follows it.
        .accessibilityLabel(content.isReversed ? "\(content.name), reversed" : content.name)
        .accessibilityValue(content.artworkDescription ?? "")
    }

    // MARK: - Shuffle stack geometry

    private static func riffleRotation(for index: Int) -> Double {
        [-6, 4, -3, 5, -4, 3][index % 6]
    }

    private static func riffleOffset(for index: Int) -> CGPoint {
        [
            CGPoint(x: -3, y: 2), CGPoint(x: 2, y: -3), CGPoint(x: -2, y: -2),
            CGPoint(x: 3, y: 3), CGPoint(x: -4, y: 1), CGPoint(x: 1, y: -4),
        ][index % 6]
    }
}

#Preview {
    RevealSequenceView(
        content: .init(
            artwork: Image(systemName: "moon.stars.fill"),
            name: "The Fool",
            isReversed: false,
            traditionalMeaning: "A moment of clarity arrives quietly, not as a thunderclap but as a settling — the sense of finally seeing a familiar room in daylight."
        ),
        onShuffleBegin: {},
        onReflectTapped: {}
    )
}
