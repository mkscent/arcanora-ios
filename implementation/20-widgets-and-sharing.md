# Widgets & sharing

## PRD references
§7.9 Widgets and sharing. `docs/PRD-reference.md` lines ~643–647.

## Goal
Build the widget suite (V1.2) and the share-card export feature — the app's primary
organic acquisition channel, designed as a poster rather than a screenshot.

## Prerequisites
Files 03 (draw engine — widgets read Daily Card state) and 06 (Home — widgets deep-link
into its Daily Card flow, and share the same "drawn/undrawn" visual language).

## Scope
In scope (V1.2, but scoped here since data dependencies exist from P0): Small/Medium/
Lock Screen widgets, undrawn-state widget behavior, share-card rendering, per-item
opt-in toggles for what a share includes, wordmark branding.
Out of scope: any server-side share-link/deep-link infrastructure beyond what's needed
for the widget to deep-link into the Daily Card flow (no public sharing backend implied
here — shares are one-way image exports, per §1.3's non-goals: "Sharing is a one-way
export of a single card or insight").

## Data model touched
Reads `Reading` (today's Daily Card, for widget state), `ReadingCard`, `CardMeaning`
(for share-card artwork/text). Writes nothing.

## Implementation steps
1. Build a WidgetKit extension target with three widget families:
   - **Small**: today's card face and name only.
   - **Medium**: card face + one line of interpretation.
   - **Lock Screen**: card name only (accessory-family widget).
2. Implement the undrawn state for all three: show a card back and a prompt to draw;
   tapping deep-links directly into the Daily Card flow (file 05, pre-configured the same
   way Home's Daily Card module launches it — reuse that exact entry point, don't build a
   second one).
3. Share timeline entries via an `App Group` container so the widget extension can read
   today's `Reading` state without duplicating the data layer — read-only access through
   file 01's repository pattern if feasible in the widget's sandbox, or a lightweight
   shared cache written by the main app specifically for widget consumption if not.
4. Build `ShareCardRenderer.swift`: renders card artwork, its name, and optionally the
   traditional meaning on a branded dark background (reuse file 00's design tokens —
   surface/void background, text/primary for name, etc. — this should look like the
   app, not a generic export template).
5. Implement per-item opt-in toggles in the share sheet: journal notes, questions, and AI
   interpretations are **never included by default** and each requires an explicit
   toggle the user must actively enable before it's included in the rendered image. Card
   artwork + name (+ optionally traditional meaning) are the only default-visible
   content.
6. Add a small wordmark to every share asset — treat this as the primary organic
   acquisition channel and design it as a poster (considered, branded, shareable-looking),
   not as a raw screenshot with a logo slapped on.
7. Gate both widgets and share-card export behind file 16's `EntitlementGate` — confirmed
   premium (product decision, since §13.2's table only lists "Widgets" explicitly: share
   export is now treated as an equally premium capability, not a free one). Free-tier
   users tapping the share action or attempting to add a widget see the locked/upsell
   path from file 16 rather than the feature executing.

## Key specs to honor
Three widget families: Small (card + name), Medium (card + one interpretation line),
Lock Screen (name only). Undrawn state always shows a card back + draw prompt, deep-
linking into the same Daily Card entry point Home uses. Share exports never include
journal notes/questions/AI interpretations by default — each needs an explicit per-item
toggle. Every share asset carries a wordmark. Both widgets and share-card export are
premium-only — gate the share action itself, not just its output.

## Acceptance criteria
Derived (§21 doesn't cover widgets/sharing directly):
- Given the Daily Card hasn't been drawn today, when any widget renders, then it shows
  the undrawn state with a card back and a working deep link into the Daily Card flow.
- Given the Daily Card has been drawn, when a widget renders, then it reflects the drawn
  state within WidgetKit's normal refresh cadence, without requiring the main app to be
  foregrounded.
- Given a user opens the share sheet from a reading, when no toggles are changed, then
  the rendered image contains only card artwork, name, and (optionally) traditional
  meaning — no journal/question/AI-interpretation text.
- Given any share asset is rendered, when inspected, then it carries the wordmark.
- Given a free-tier user, when they attempt to add a widget, then WidgetKit's gallery
  entry either shows a locked/upsell state or the widget itself renders a locked-state
  view driving back into the app's paywall (widgets can't present an in-app paywall
  sheet directly, so the locked visual state is the mechanism).
- Given a free-tier user, when they tap the share action on a reading, then the paywall
  opens naming the locked feature (per §14.2's "locked feature tapped" trigger) instead
  of the share sheet rendering.

## Open decisions
None from §20 directly, though this file ships at V1.2 per §18.2's scope-by-release
table — do not treat it as P0-blocking, but its data-read dependencies (step 3) are
worth validating early since they touch the same repository layer file 01 defines for
P0.
