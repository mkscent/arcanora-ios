# Onboarding

## PRD references
§7.2 Onboarding. `docs/PRD-reference.md` lines ~554–585.

## Goal
Build the 6-step onboarding sequence that ends with a genuine, free, real-AI first
reading — the product's core demo — and sets the preferences that shape every
subsequent interpretation.

## Prerequisites
Files 05 (reading flow — step 5 embeds a full real reading) and 06 (Home — onboarding
completes into it).

## Scope
In scope: all 6 steps, the four-dot progress indicator, anonymous-account completion,
deferred notification permission request.
Out of scope: the reading itself (file 05, reused as-is for step 5), the actual
notification scheduling logic (file 17 — this file only owns the permission-request UI
moment and the time-picker default).

## Data model touched
Creates/updates `Profile`, `Preferences` (interests, experience level, reading style),
`NotificationPreference` (daily card time, opt-in state). Step 5 creates a real `Reading`
via file 05's flow.

## Implementation steps
1. Create `Arcanora/Features/Onboarding/OnboardingFlowView.swift`, a linear 6-step flow.
   Back is always available from steps 2–6. A four-dot progress indicator renders only on
   steps 2–4 (not on 1, 5, or 6) so the "bounded sequence" feeling applies specifically to
   the preference-gathering steps.
2. **Step 1 — Introduction**: one sentence, one card image, one button. No feature tour,
   no carousel. Copy: "Tarot that remembers your journey." Not skippable (n/a — it's the
   entry point).
3. **Step 2 — Interests**: multi-select chips — Love, Career, Personal growth,
   Relationships, Spirituality, General guidance. Minimum one required to proceed (disable
   the continue button until ≥1 selected). Not skippable. Persist to `Preferences` —
   this feeds question-field placeholder weighting (§6.9, file 05) and interpretation
   emphasis (file 08's context assembly).
4. **Step 3 — Experience**: single select — New to tarot / Tried it / Occasional /
   Experienced. Not skippable. Sets teaching density and vocabulary level for AI output
   (file 08/09 consume this).
5. **Step 4 — Reading style**: single select — Short & direct / Detailed / Reflective /
   Traditional. Not skippable. Directly controls interpretation length/register (file
   08/09 consume this).
6. **Step 5 — First reading**: launch `ReadingFlowView` (file 05) in full, for real,
   with real AI interpretation — this is not a mocked/scripted demo. It is free for
   every user regardless of tier and does not count against any free-tier allowance (flag
   this reading or otherwise exempt it in file 05/09's rate-limit accounting). Not
   skippable.
7. **Step 6 — Notifications**: requested only *after* step 5's reading completes, framed
   around the concrete benefit: "A card each morning?" with a time picker defaulting to
   08:00 local. Skippable — declining must be frictionless and must never be re-prompted
   again within the same session. Hook into file 17's actual permission request /
   scheduling; this step owns only the framing UI and the chosen default time.
8. On completion of step 6 (whether accepted or skipped), transition into an **anonymous
   local account** — no sign-up, no Sign in with Apple prompt anywhere in this flow (per
   [DECISION D-8], closed: iCloud is identity, no account step exists). Route directly
   into Home (file 06).
9. [ASSUMPTION, flagged for post-launch A/B test — do not treat as settled]: the PRD notes
   Sign in with Apple / iCloud-sync-value messaging should appear "at the first
   sync-worthy action, typically the first journal save," not during onboarding. Do not
   add any iCloud/account messaging inside this onboarding flow — that prompt belongs to
   file 13 (Journal), triggered at first save.

## Key specs to honor
6 steps total, 4 precede the first reading. Steps 2–4 are not skippable; step 6 is
skippable with zero re-prompt in-session. Notification time picker defaults to 08:00
local. Progress dots appear only on steps 2–4. Step 5's reading is real (not a canned
demo) and free for all users regardless of allowance state.

## Acceptance criteria
Derived in the PRD's §21-style given/when/then, since §21 doesn't explicitly cover
onboarding:
- Given a new user, when they reach step 2, then the continue action is disabled until at
  least one interest chip is selected.
- Given a user completes step 4, when step 5 begins, then a real `ReadingFlowView`
  session runs with live AI interpretation, not placeholder/mock content.
- Given a user declines the notification permission at step 6, when onboarding
  completes, then no further permission prompt appears in that session.
- Given onboarding completes, when the user lands on Home, then no account-creation or
  sign-in screen has been shown anywhere in the flow.
- Given the user backs up from step 4 to step 3, when they return to step 4, then their
  step-4 answer (if previously made) is preserved, not reset.

## Open decisions
[DECISION D-8] Closed — no account step, confirmed by this file's design.
[ASSUMPTION] Deferred Sign-in-with-Apple timing (first journal save, not onboarding) is
unvalidated and slated for a post-launch A/B test — do not treat step 8/9 above as final
without checking file 13/18 for whether that test has since resolved.
