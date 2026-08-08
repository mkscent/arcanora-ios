# Reading flow

## PRD references
§7.4 Reading flow, §6.7 Latency budgets and the decoupling rule, §9.4 Rate limits (free
allowance triggers). `docs/PRD-reference.md` lines ~597–627, ~407–454, ~769–783.

## Goal
Build the one shared flow that serves every spread type: frame the question → draw →
reveal → interpretation → actions. This is the app's core loop and the primary surface
that files 03 (draw engine), 04 (motion), and 08 (AI context) plug into.

## Prerequisites
Files 03 (draw engine) and 04 (motion/haptics system) must both be complete and tested
independently before wiring them together here.

## Scope
In scope: the 5-step flow UI, question framing screen, the two deliberate omissions
(no draw-again on interpretation, no in-flow rating prompt), wiring the AI request to
fire at beat 2 per the decoupling rule, free-tier limit handling entry point.
Out of scope: the AI gateway itself (file 10), the AI conversation sheet (file 12 — this
file only renders the "Ask a follow-up" entry point that opens it), journal composer
UI (file 13 — this file only renders the "Save to journal" entry point).

## Data model touched
Reads `Spread`/`SpreadPosition` (file 02), creates `Reading`/`ReadingCard` (via file 03's
`DrawEngine`), reads `Preferences` for reversal setting.

## Implementation steps
1. Create `Arcanora/Features/Reading/ReadingFlowView.swift` as a `NavigationStack`-based
   flow with 5 steps, all sharing one `ReadingFlowViewModel` so step-to-step state
   (question text, category, spread, drawn cards) isn't re-fetched or lost.
2. **Step 1 — Frame the question**: optional multiline `QuestionFieldShell` (file 00),
   explicitly labelled "optional"; category chips (Love, Career, Personal growth,
   Relationships, Spirituality, General guidance — same set as onboarding's interests,
   §7.2); spread selector, shown only when entered from the Read tab (Daily Card and Home
   quick-actions skip straight to a preset spread). Always render a "Draw without a
   question" text button — do not make the question field feel required even visually.
3. **Step 2 — Draw**: full-bleed layout, 32pt ritual margins (not the standard 20pt
   screen margin — use `Spacing.ritualMargin` from file 00), near-empty: single card back
   + one instruction line. For multi-card spreads, require one tap per position, showing
   the position name above the deck (e.g. "Situation"). Call `DrawEngine` once per tap
   (or once for the whole spread, per its API from file 03) — do not pre-draw before the
   user taps.
4. **Step 3 — Reveal**: use `RevealSequenceView` from file 04 unmodified. For three-card
   spreads, reveal each card in sequence with 400ms between card starts, and fire a
   single combined haptic on the last card only (not three separate completions). This is
   a reading-flow-level sequencing rule on top of file 04's single-card sequence — don't
   reimplement the beat logic here, just orchestrate multiple instances of it.
5. **Beat-2 hook**: pass a closure into `RevealSequenceView.onShuffleBegin` that
   dispatches the AI interpretation request (file 08's context assembly → file 10's
   gateway) immediately, before any card is visible. This is the decoupling rule from
   §6.7 — do not wait for reveal completion to fire the request. Store the in-flight
   request/stream handle on the view model so step 4 can bind to it whenever it arrives.
6. **Step 4 — Interpretation**: card artwork pinned at top (tap to enlarge full-screen —
   simple sheet/fullscreen cover, no special animation required). Below, in fixed order:
   Traditional meaning (rendered instantly from local `CardMeaning` data, zero network
   dependency — this must render even if the AI request from step 5 never resolves) → "For
   your question" section (streamed AI text beneath its own heading, token-by-token
   rendering, soft cursor, never re-flowing already-rendered text — see file 08/10 for the
   streaming contract this view consumes) → "A reflection" (one question, serif, italic,
   pulled from the reflection prompts pool or AI-generated per §9.1) → actions (step 5).
   If the AI request fails or times out (20s hard timeout per §6.7's table), render the
   Partial state (file 19) with a quiet "Interpret this for me" inline retry — never an
   error dialog, and the reading remains fully saveable regardless.
7. **Step 5 — Actions**: Save to journal (primary — opens file 13's composer sheet), Ask
   a follow-up (secondary, opens file 12's AI conversation sheet; premium-gated after the
   free allowance per §9.4 — check entitlement via file 16 before opening, else route to
   paywall naming the specific limit), Share (tertiary — file 20).
8. **Enforce the two deliberate omissions** explicitly (add a code comment referencing
   this PRD section so a future contributor doesn't "fix" them back in):
   - No "draw again" affordance anywhere on the interpretation screen. New readings start
     fresh from Read or Home only.
   - No rating/feedback prompt anywhere inside this flow. Feedback collection (if any)
     lives in the journal entry view, not here.
9. Wire free-tier limit checks at flow entry (before step 2's draw): if the user has
   exhausted their weekly one-card/three-card allowance (§13.2 — 3/week one-card, 1/week
   three-card free tier) or lifetime/weekly AI interpretation allowance (§9.4 — 3
   lifetime then 1/week free), stop the flow before drawing and open the paywall naming
   the specific limit hit (file 16 owns the paywall itself; this file owns the trigger
   point and the check).
10. Handle offline entry: if there's no network when step 5 opens "Ask a follow-up" or
    when interpretation is pending, render AI entry points disabled with the reason
    stated (never hidden), and leave a persistent "Interpret this" action on the saved
    reading for use after reconnection.

## Key specs to honor
Three-card reveal: 400ms between card starts, single combined haptic on the last card.
AI request fires at the **start** of beat 2 (shuffle begin), not on reveal completion.
Traditional meaning: 0ms after reveal, zero network path. AI first token: 1.2s p50 / 2.8s
p95, streamed; if no token by 8s show inline retry (reading stays complete without it);
hard timeout 20s → partial text retained, retry offered. No draw-again, no in-flow rating
— both are deliberate, not oversights. Free tier: 3 one-card reads/week, 1 three-card
read/week, 3 lifetime AI interpretations then 1/week.

## Acceptance criteria
(from §21.1 and §21.2)
- Given a user who has not drawn today, when they open the flow via Daily Card, then the
  §6.6 sequence completes in 1,800ms ±50ms regardless of network state, and the AI
  request is dispatched at beat 2.
- When the reveal completes, then the card name and full traditional meaning are visible
  with zero network dependency.
- When the AI request succeeds, then the personal interpretation streams beneath the
  traditional meaning under its own heading, first token within 2.8s p95.
- When the AI request fails or times out at 20s, then the screen remains complete and
  valid, an inline retry appears, no error dialog is shown, and the reading is still
  saveable.
- When the user is offline, then AI entry points render disabled with a stated reason,
  and a persistent "Interpret this" action remains on the reading for use after
  reconnection.
- When a free user exhausts their AI or reading allowance, then the paywall opens naming
  the specific limit reached — never a generic upsell.
- Given any completed reading, when the interpretation screen is inspected, then no
  "draw again" control and no rating/feedback prompt exist anywhere on it.

## Open decisions
None directly, but this file's paywall trigger (step 9) depends on file 16's
implementation of [DECISION D-6] (payment-gated trial) being resolved before those exact
limit numbers are finalized in copy.
