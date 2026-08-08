# Home screen

## PRD references
§7.3 Home. `docs/PRD-reference.md` lines ~587–596.

## Goal
Build the Home tab: one job, get the user into today's reading in one tap, with
everything else secondary and below the fold.

## Prerequisites
File 05 (reading flow — Home launches directly into it) must exist so Home's primary
action has somewhere to go.

## Scope
In scope: Daily Card module (undrawn/drawn states), quick actions row, Continue
affordance, recent reading row, insight-preview placeholder (P0 stub), post-draw
state change.
Out of scope: the reading flow itself (file 05), the insight engine's real computation
(file 15 — P0 only needs a progress-count query here), paywall UI (file 16).

## Data model touched
Reads `Reading` (today's Daily Card, most recent reading, draft-without-journal
detection), reads `JournalEntry` (draft detection), reads insight progress count
(simple `Reading` count query, not the insight engine itself).

## Implementation steps
1. Create `Arcanora/Features/Home/HomeView.swift` with sections top-to-bottom exactly in
   this order, since order encodes priority: Greeting, Daily Card module, Quick actions
   row, Continue (conditional), Recent reading, Insight preview.
2. **Greeting**: time-aware, quiet text ("Good morning" / "Good afternoon" / "Good
   evening" based on device local time). No user name unless explicitly provided during
   onboarding. No exclamation marks — enforce this in copy review, not code.
3. **Daily Card module**: the dominant element, ~55% of viewport height. Two states:
   - Undrawn: `CardBackView` + today's date + single `PrimaryButton` "Draw today's card"
     that launches `ReadingFlowView` (file 05) pre-configured for the Daily Card spread.
   - Drawn: `CardFaceView` at reduced scale, card name, one line of the interpretation
     (truncate to one line, don't reflow), `SecondaryButton` "Continue reflecting" that
     reopens the same `Reading`'s interpretation screen (not a new draw).
   Query file 03's `DrawEngine`/repository for "has today's Daily Card been drawn" on
   appear and on scene-foreground (catch the case where a draw happened on another device
   and synced in).
4. **Quick actions row**: One Card · Three Card · Ask Tarot, horizontally arranged, equal
   visual weight, explicitly **no gold** on this row (gold is reserved for the Daily Card
   primary action) — use `SecondaryButton` or a plain equal-weight chip style. Each
   launches `ReadingFlowView` pre-configured for that entry point (Ask Tarot pre-fills
   step 1's spread selector to "Your question" / One Card spread with focus in the
   question field).
5. **Continue**: only rendered if a `Reading` exists that was never interpreted-viewed, or
   has a draft `JournalEntry` left unsaved. Tapping resumes exactly where it was left off.
   Hidden entirely otherwise — no empty-state placeholder for this row.
6. **Recent reading**: a single row (not a list, not a carousel — deliberately, per PRD:
   "Carousels here invite browsing, and browsing is not the behaviour we want on Home").
   Shows the most recent completed reading; tapping opens its journal/interpretation
   detail view (file 13).
7. **Insight preview**: P0 renders a quiet progress line only — "Patterns appear after 10
   readings — you have {n}" — computed from a simple count of completed readings, not
   the insight engine (file 15 ships the real feature at V1.2). Do not build any
   statistics UI here.
8. **Post-draw state change**: after the Daily Card is drawn, Home must visibly change
   for the rest of that day — the PRD is explicit this should "feel like a finished
   ritual rather than an unchanged screen with a checkmark." Concretely: swap layout to
   the Drawn state (step 3) rather than overlaying a badge/checkmark on the undrawn
   layout.
9. Handle the local-only / offline sync status (from file 01/18) as a quiet, non-blocking
   indicator only — never gate any of Home's content on sync state.

## Key specs to honor
Daily Card module ≈55% of viewport. Quick actions row has no gold anywhere. Recent
reading is a single row, never a carousel/list. Insight preview in P0 is a progress line
only, never a fabricated statistic. No exclamation marks in greeting copy.

## Acceptance criteria
(from §21.1, Home-relevant subset)
- Given a user who has not drawn today, when they open Home, then the Daily Card module
  shows an undrawn state with a single primary action, within 1.0s p50 of cold start
  (skeleton home with cached Daily Card state if the real state isn't ready yet — see
  file 19 for the loading-state contract).
- Given the user has already drawn today, then no re-draw affordance exists anywhere on
  Home.
- Given a reading was drawn on another device and synced, when Home next appears, then it
  reflects the drawn state without requiring a manual refresh.
- Given the quick actions row, when inspected, then no element uses the gold accent
  token.
- Given fewer than 10 completed readings exist, when Home renders the insight preview,
  then it shows the honest progress count, never a fabricated pattern statement.

## Open decisions
None directly.
