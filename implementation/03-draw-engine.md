# Draw engine

## PRD references
§8 Draw engine (all subsections), §11.2 (`Reading`, `ReadingCard`). `docs/PRD-reference.md`
lines ~648–704.

## Goal
Build the single, most-executed code path in the app: cryptographically-random,
uniform, no-replacement card drawing; Daily Card determinism across timezones, crashes,
and reinstalls; and spreads defined as data. This is the trust foundation the whole
product sits on — treat it with the rigor the PRD insists on, not as a trivial RNG call.

## Prerequisites
Files 01 (Reading/ReadingCard/Spread entities) and 02 (spread data records, card content
loaded so drawn cards resolve to real content).

## Scope
In scope: randomization, draw-without-replacement, reversal logic, Daily Card
determinism (all cases in §8.2's table), commit-before-reveal persistence ordering,
monotonic sequence numbers, the 6 P0 spread definitions.
Out of scope: the reveal *animation* (file 04 consumes this engine's output but owns the
visual sequence), the reading flow UI (file 05), AI interpretation (files 08/10).

## Data model touched
`Reading` (create), `ReadingCard` (create, one per drawn card), `Spread`/`SpreadPosition`
(read-only, seeded by file 02).

## Implementation steps
1. Create `Arcanora/Engine/DrawEngine.swift`. Core draw function signature: given a
   `Spread` (ordered `SpreadPosition` list) and `reversalsEnabled: Bool`, return an
   ordered array of `(card: Card, position: SpreadPosition, isReversed: Bool)`.
2. Randomization: use `SystemRandomNumberGenerator` (CSPRNG) exclusively. Never seed it,
   never derive from user ID, never make it reproducible. This is [DECISION D-3] — build
   for the "fair, uniform, disclosed" recommendation; do not add any weighting toward
   question/interests/history, even as a future-flag — §10's statistics assume a
   genuinely fair deck.
3. Draw without replacement within a single spread — shuffle the full 78-card deck (or
   the active `Deck`'s card set) and take the first N, never allowing the same card twice
   in one spread. Write a test that runs thousands of Celtic-Cross-sized draws and
   asserts zero duplicates.
4. Reversals: independent 50/50 coin flip per card (not per spread), on by default,
   governed by a `Preferences.reversalsEnabled` toggle. Changing the toggle affects only
   future draws — never rewrite `isReversed` on existing `ReadingCard` records.
5. Persistence ordering (draw integrity, §8.1): the moment a draw is committed, before
   the reveal animation runs, write the `Reading` + `ReadingCard` records to the local
   store AND enqueue them to CloudKit sync. Each `Reading` gets: client-generated UUID,
   a monotonic per-user sequence number (query the last sequence number and increment —
   guard this against concurrent-write races), and a draw timestamp. Once written, these
   fields and the drawn cards are never mutated (`Reading` immutability is enforced at
   the data layer in file 01; this engine must never attempt to write a `Reading` twice).
6. Daily Card determinism — implement every case in §8.2's table explicitly, with a test
   per row:
   - Already drawn today → return the existing `Reading` for today, never generate a new
     draw. "Today" is anchored to the user's local timezone **at the moment of the
     original draw**, not re-evaluated against the current timezone.
   - App killed mid-reveal → since the record was persisted at commit (step 5, before
     reveal), on relaunch the same card loads already-revealed; expose a flag so file 05
     can offer "replay the reveal animation" without re-drawing.
   - Reinstall/new device, signed in → the Daily Card record restores from CloudKit; same
     card.
   - Reinstall, anonymous, no backup → history is lost; this engine has nothing to
     restore. Do not silently redraw — surface an explicit "no card for today yet" state.
   - Timezone change mid-day → do not grant a second card. Compare against the stored
     draw-day (anchored at original timezone), not the live device timezone.
   - Draw at 23:58 local → belongs to that calendar day. Next card available at the next
     local midnight (i.e., possibly 2 minutes later) — this is accepted PRD behavior, do
     not add dampening logic.
   - Missed days → no backfill logic anywhere in this engine. Absence in history is valid
     state, not an error.
7. Seed and hard-code the 6 P0 spreads as `Spread`/`SpreadPosition` data records (via file
   02's content pipeline, not Swift enums): Daily Card (1, "Today"); One Card (1, "Your
   question"); Past/Present/Future (3); Situation/Challenge/Advice (3); Mind/Body/Spirit
   (3); You/Them/The relationship (3); Problem/Cause/Solution (3). Confirm the engine
   works purely from `Spread` data with zero spread-specific code branches — this is what
   makes custom spreads (V1.1) an additive UI change, not an engine change.
8. Add `DrawEngineTests.swift`: uniformity (chi-square sanity check over a large sample,
   not a strict proof), no-duplicate-within-spread, reversal independence, and every
   §8.2 case as a discrete test using an injectable clock/calendar so timezone tests don't
   depend on the actual system clock.

## Key specs to honor
`SystemRandomNumberGenerator`, not seeded, not reproducible, not derived from user ID.
Draw-without-replacement per spread. Reversals 50/50 per card, on by default. Commit to
local store + enqueue to CloudKit **before** reveal completes. Every `Reading` carries a
client UUID, a monotonic per-user sequence number, and a draw timestamp. Daily Card is
fixed once drawn for that (user, local day) — no re-draw affordance may exist anywhere
once drawn. 6 P0 spreads, all single-card-or-three-card, no code branching per spread —
spreads are pure data.

## Acceptance criteria
(from §21.1, engine-relevant subset)
- Given a user who has not drawn today, when they open Home, then an undrawn state is
  available with no prior card cached.
- Given the app is killed mid-reveal and relaunched, then the same card is shown, already
  revealed, with a replay-animation option — no new draw occurs.
- Given the user has already drawn today, then no code path in this engine can produce a
  second `Reading` for that local day.
- Given the device timezone changes after drawing, then no additional card is granted for
  that reading day.
- Given a Celtic-Cross-sized draw (10 cards) run 1,000 times in a test, then zero
  duplicate cards appear within any single spread.
- Given the reversal toggle is changed in Preferences, when existing readings are
  inspected, then their recorded `isReversed` values are unchanged — only future draws
  are affected.

## Open decisions
[DECISION D-3] Fair vs weighted draw — this file is built strictly for the "fair and
uniform" recommendation. If D-3 is ever revisited toward weighting, this entire engine
and §10's insight-engine math need to be re-derived together; do not partially implement
weighting here.
