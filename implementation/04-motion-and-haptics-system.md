# Motion & haptics system

## PRD references
§6.6 Motion system (all subsections), §6.8 Haptics, §6.7 Latency budgets and the
decoupling rule. `docs/PRD-reference.md` lines ~344–477 (motion/haptics),
~407–454 (latency budgets).

## Goal
Build the reusable reveal-sequence component and haptic engine that implement the
product's single signature moment — the beat-by-beat card reveal — plus the general
duration/easing tokens used everywhere else, and the Reduce Motion parallel path. This
is UI infrastructure only; file 05 wires it into the actual reading flow.

## Prerequisites
File 00 (motion duration/easing token *values* already defined in `Motion+Tokens.swift`;
this file builds the sequencing logic on top of them).

## Scope
In scope: the full reveal sequence component (tappable-through), Reduce Motion parallel
path, Core Haptics shuffle pattern + standard `UIFeedbackGenerator` events, the
architectural decoupling of reveal timing from network calls.
Out of scope: firing the actual AI request (file 08/10 own that; this file only exposes
the hook point at "beat 2" for file 05 to call into), any specific screen layout.

## Data model touched
None directly — this is presentation-layer only.

## Implementation steps
1. Create `Arcanora/DesignSystem/Motion/RevealSequenceView.swift`. It must accept: the
   card(s) to reveal, a closure to invoke at beat 2 (`onShuffleBegin`, the point where the
   caller fires the AI request — see step 6), and render the full 6-beat sequence
   below as a state machine (`enum RevealBeat { case commit, shuffle, settle, flip, name,
   settle2 }`), driven by a single internal timer/animation chain, not scattered
   `DispatchQueue.asyncAfter` calls.
2. Implement each beat exactly per §6.6's table:
   - **Commit** (0ms): tap registers, Draw button fades 120ms, background dims 8%. Fire
     light-impact haptic.
   - **Shuffle** (0–700ms): stack of 5–7 card backs riffles with slight rotation and
     2–4pt offsets, loose/physical motion (not mechanical/linear). **Call
     `onShuffleBegin` at the start of this beat** — this is where file 05/08 fires the AI
     request, before the user has seen anything (§6.7's decoupling rule). Fire the
     3-transient Core Haptics shuffle pattern (step 7).
   - **Settle** (700–900ms): stack collapses to single centred card back; everything else
     fades to 0.
   - **Flip** (900–1,500ms): 3D Y-axis rotation using the `motion/ritual` spring token
     (response 0.55, damping 0.80). Soft radial gold glow rises to 40% opacity at the
     halfway point (~1,200ms), falls to 0 by 1,500ms. Fire medium-impact haptic at
     exactly 1,180ms (the moment of face-visibility, not beat start).
   - **Name** (1,500–1,700ms): card name fades up beneath artwork in Ritual type style,
     12pt upward rise.
   - **Settle** (1,700–1,800ms): traditional meaning + "Reflect" affordance fade in at
     60% opacity, then to full.
   Total elapsed: 1,800ms ±50ms, fixed, never network-dependent (§21.1 acceptance
   criterion — write a test asserting the sequence completes in this window regardless of
   whether `onShuffleBegin`'s async work has resolved).
3. Implement tap-through: a tap during beats 2–4 (shuffle/settle/flip) immediately
   completes the flip and jumps to beat 5 (name). Never allow skipping beat 1 (commit)
   or arriving at an intermediate visual state — always land cleanly on a beat boundary.
4. Implement the Reduce Motion path as a fully parallel code path, not a stripped-down
   version of the same code: no riffle, no 3D flip. Card cross-fades over 300ms; the gold
   glow renders as a static 200ms bloom instead of the rising/falling radial. **The same
   haptics fire at the same relative beats** — Reduce Motion changes visuals, never the
   haptic/timing contract. Check `UIAccessibility.isReduceMotionEnabled` and re-check on
   `UIAccessibility.reduceMotionStatusDidChangeNotification` (don't cache it stale across
   a session).
5. Enforce the "never animate the same element twice" rule from §6.6 in code review /
   a comment on `RevealSequenceView` — no element should both move and scale and fade
   simultaneously except the card itself during the flip.
6. Build `Arcanora/DesignSystem/Motion/MotionTokens+Animations.swift` exposing the
   general-purpose tokens as ready-to-use SwiftUI `Animation` values
   (`.motionInstant`, `.motionQuick`, `.motionStandard`, `.motionDeliberate`) for use
   across all other screens (button press, sheet dismiss, tab change, screen push, card
   movement/spread layout) — these are the non-ritual motion cases, distinct from the
   reveal sequence itself.
7. Build `Arcanora/DesignSystem/Haptics/HapticEngine.swift`: wraps `UIFeedbackGenerator`
   (selection/impact/notification) for standard events per §6.8's table (card selection,
   draw commit, face-visible, journal saved, mood selected, error, insight unlocked), and
   a Core Haptics pattern (`CustomShuffleHaptic`) for the shuffle: three transients,
   intensity 0.4, sharpness 0.3, at 140/340/560ms. Respect a single master Settings
   toggle (stub the toggle's storage here; file 18/Profile owns the actual Settings UI)
   and the system haptic setting — both must disable all haptics when off.
8. Confirm haptics never substitute for a visual state change (i.e., every haptic call
   site in this file has a corresponding visual change already happening at that moment
   — this is a code-review checklist item, not a runtime check).

## Key specs to honor
Total reveal: 1,800ms ±50ms, fixed regardless of network state. Beat timings: commit 0ms,
shuffle 0–700ms, settle 700–900ms, flip 900–1,500ms (medium haptic at 1,180ms), name
1,500–1,700ms, settle 1,700–1,800ms. Shuffle haptic: 3 transients, intensity 0.4,
sharpness 0.3, at 140/340/560ms. Duration tokens: instant 120ms easeOut, quick 220ms
easeOut(0.2,0,0,1), standard 320ms easeInOut, deliberate spring(0.5, damping 0.85), ritual
spring(0.55, damping 0.80) — ritual is reveal-flip only, never reused elsewhere. Reduce
Motion: 300ms cross-fade, 200ms static glow bloom, identical haptic timing.

## Acceptance criteria
(from §21.1)
- When the user taps Draw, then the sequence completes in 1,800ms ±50ms regardless of
  network state, and `onShuffleBegin` fires at beat 2's start (test with a deliberately
  slow/never-resolving closure and confirm the visual sequence is unaffected).
- When a tap occurs during beats 2–4, then it jumps immediately to beat 5.
- When Reduce Motion is enabled, then the cross-fade path runs with identical timing
  anchors and identical haptics to the full-motion path.
- When VoiceOver is active during a reveal, then the reveal does not steal focus
  mid-announcement (coordinate with file 19 for the full VoiceOver contract; this file
  must at minimum not force-move accessibility focus during beats 1–4).
- No single element is both moved, scaled, and faded simultaneously except the card
  itself during the flip beat.

## Open decisions
None — this file has no dependency on any unresolved §20 decision.
