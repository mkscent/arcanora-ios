# Notifications

## PRD references
§15 Notifications (all subsections), §6.12 (streak anti-pattern), §7.2 step 6
(permission-request moment). `docs/PRD-reference.md` lines ~1055–1081.

## Goal
Build the notification system: daily card reminder, reflection/weekly/monthly
reflection prompts, and lifecycle/win-back messages — all governed by hard caps and a
strict no-guilt policy.

## Prerequisites
Files 06 (Home) and 07 (onboarding — owns the permission-request UI moment this file's
scheduling logic hooks into).

## Scope
In scope: permission request timing/logic, per-category scheduling, quiet-hours, hard
caps, category toggles UI (Settings section), copy-direction enforcement at the code
level (structural, not just a copy review).
Out of scope: the monthly reflection *content* generation (file 15 — this file just
delivers it as a notification once file 15 produces it), Profile/Settings screen
structure beyond the notification-preferences section (file 18 or a dedicated settings
pass may own the rest of Settings).

## Data model touched
`NotificationPreference` (per-category on/off, daily card time, quiet hours).

## Implementation steps
1. Request notification permission **only after the first reading completes** (file 07
   step 6 owns the UI moment; this file provides the actual `UNUserNotificationCenter`
   authorization call it triggers). Never request earlier — this is called out explicitly
   as a §6.12 anti-pattern ("Requesting notification permission before the user has seen
   a reading").
2. On decline: never re-prompt in the same session. Permit exactly one re-ask after 14
   days of active use, and only from a contextual entry point (e.g. Settings, or a
   specific in-context moment) — never a blind system-level re-prompt.
3. Implement each notification type per §15's table, as independently schedulable
   categories:
   - **Daily card**: on by default, 08:00 local (user-adjustable), copy invitational and
     specific ("Your card is waiting.") — never guilt-based copy.
   - **Reflection reminder**: off by default, evening-timed, targeted at users who draw
     but rarely journal (this file schedules it; the "draws but rarely journals" signal
     comes from file 13/15's data — coordinate the trigger condition, don't guess at it
     independently).
   - **Weekly reflection**: on by default (V1.2), Sunday evening summary.
   - **Monthly reflection**: on by default (V1.2), described as "the highest-value
     notification in the product" — treat its delivery reliability as a priority item,
     not an afterthought, once file 15 ships the content it delivers.
   - **Streak**: never sent, under any configuration, ever. Do not build a code path that
     could send a streak notification even behind a flag — per §6.12, streaks display in
     Profile only and nowhere else. Treat "no streak notification code path exists" as a
     literal implementation requirement, not just a default-off setting.
   - **Lifecycle/win-back**: off by default, opt-in per category, capped at max one per
     week across all lifecycle types combined.
4. Implement quiet-hours: a user-configurable window in Settings during which no
   notification of any category fires (queue or drop, per user preference — clarify
   which; recommend queue-and-deliver-at-window-end for daily card, drop for anything
   time-sensitive like a same-day reflection prompt).
5. Enforce the hard cap: **two notifications per day, across every category, no
   exceptions.** Implement this as a single cross-category counter/scheduler gate, not a
   per-category limit that could combine to exceed 2 — if the daily card and a lifecycle
   message would both fire the same day, the gate must suppress one, not silently allow
   both.
6. Build the Settings section for per-category toggles and the quiet-hours window
   picker, reachable from Profile (file 18 or whichever file owns the Settings shell —
   coordinate placement).
7. Enforce copy-direction rules at review time using the §15 table's "Copy direction"
   column as a checklist for every notification string added to the codebase — no code-
   level enforcement is possible for tone, so flag this as a mandatory human review gate
   on any PR touching notification copy.

## Key specs to honor
Daily card default: on, 08:00 local, adjustable. Reflection reminder: off by default.
Weekly/monthly reflection: on by default, V1.2. Streak: **never sent**, no exceptions, no
code path. Lifecycle/win-back: off by default, opt-in, max 1/week across all lifecycle
types combined. Hard cap: 2 notifications/day across every category, no exceptions.
Permission requested only after first reading; one re-ask permitted after 14 days from a
contextual entry point only.

## Acceptance criteria
Derived (§21 doesn't cover notifications directly, so these follow the PRD's own
given/when/then style):
- Given a user has not yet completed a reading, when any code path in the app runs, then
  no notification permission prompt is ever presented.
- Given a user declines the notification permission, when the same session continues,
  then no further prompt appears; a re-prompt is only possible after 14 days of active
  use.
- Given any combination of enabled notification categories, when the scheduler runs on
  a single day, then no more than 2 notifications are delivered that day, regardless of
  category count.
- Given the streak feature (file 6/Profile), when the entire notification codebase is
  searched, then no code path references sending a streak-related notification.
- Given a user sets quiet hours, when a notification would otherwise fire inside that
  window, then it is queued or dropped per the configured behavior, never delivered
  inside the window.

## Open decisions
None directly.
