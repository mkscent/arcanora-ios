# States & accessibility

## PRD references
§6.10 States, §6.11 Accessibility. `docs/PRD-reference.md` lines ~495–520.

## Goal
Apply the six required states (loading/empty/partial/offline/error/locked) and the full
accessibility contract as a cross-cutting pass across every screen built in files 05–17.
This is explicitly not optional polish — "a screen without its error and empty states
specified is not ready for engineering" is a direct PRD quote, and accessibility is
"treated as a requirement, not a checklist item" given the target audience profile
(often used in bed, at low brightness, one-handed, before contacts are in).

## Prerequisites
Files 05 through 17 should exist in some form before this pass runs — it audits and
completes their state/accessibility coverage rather than building new screens from
scratch. In practice, run this file's checklist against each screen as it's built, not
only as a single end-of-project pass, but treat this file as the authoritative
gate before any screen is considered done.

## Scope
In scope: the six-state checklist applied per screen, VoiceOver labels/descriptions,
Dynamic Type through AX5, Reduce Motion/Reduce Transparency, contrast verification,
color-independent meaning, keyboard/Voice Control support for the journal composer.
Out of scope: building new features to satisfy a state (e.g. this file doesn't invent
new empty-state copy for a screen that doesn't exist yet — it audits screens that do).

## Data model touched
None — this is a presentation/QA layer over existing data flows.

## Implementation steps
1. For **every** screen built in files 05–17, verify all six states from §6.10 are
   explicitly designed and implemented, not defaulted to a generic system behavior:
   - **Loading**: skeletons matching final layout geometry — no spinners anywhere in the
     core loop (reading flow, journal, encyclopedia), no branded loading animation (it
     draws attention to the wait, which contradicts §6.1's "silence is a design element"
     principle).
   - **Empty**: one serif line of copy + one action, written as an invitation, not an
     absence — e.g. Journal's empty state reads "Your readings will gather here," never
     "No entries." Audit every empty-state string in the codebase against this rule.
   - **Partial**: reading complete but AI text missing/truncated — must look intentional
     (traditional meaning stands alone, quiet "Interpret this for me" retry beneath), not
     broken. File 05 already implements this for the reading flow specifically — confirm
     it, don't rebuild it.
   - **Offline**: persistent but unobtrusive banner; encyclopedia, history, journal, and
     card draw all remain fully functional (confirm each of these four explicitly, they're
     named individually in the PRD); AI entry points render disabled with the reason
     stated, never hidden.
   - **Error**: inline, in place — never a full-screen takeover, never a system alert for
     recoverable failures. Copy states what happened and what to do, in that order (audit
     error strings against this two-part structure).
   - **Locked (premium)**: feature visible with its value legible, blurred or truncated
     rather than absent; tapping opens the paywall with context about what specifically
     was locked (file 16 owns the paywall; this file confirms every locked-state
     entry point actually passes that context through).
2. Implement VoiceOver requirements:
   - Every card has a written artwork description (file 02's `artworkDescription` field,
     P0-required, already specified there — confirm it's actually wired into every
     `CardFaceView` instance's accessibility label across every screen that renders one,
     not just the encyclopedia).
   - Reversal is never conveyed by rotation alone anywhere — confirm the burgundy
     hairline + "Reversed" overline (file 00) is present everywhere a reversed card
     renders, and the VoiceOver label reads exactly "The Hermit, reversed" (name + comma +
     orientation, consistent phrasing across the app).
   - The reveal sequence (file 04) does not steal VoiceOver focus mid-announcement —
     verify this specifically with VoiceOver enabled during a live reveal, not just by
     code inspection.
3. Implement Dynamic Type support through **AX5** (the largest accessibility size, beyond
   standard largest) on every screen: layouts must reflow, never truncate. The reveal
   screen specifically switches to a scrolling layout at accessibility sizes (explicit
   PRD requirement) — verify this transition exists and looks intentional, not just
   technically non-clipping.
4. Verify Reduce Motion and Reduce Transparency are fully honored everywhere motion/
   translucency appears, not just in file 04's reveal sequence — audit tab bar
   translucency, sheet presentations, and any other transparency/motion effect against
   both settings.
5. Verify contrast: all text meets WCAG AA (4.5:1); confirm gold-on-void specifically
   passes AA at the sizes it's actually used at (file 00's tokens claim this, this step
   re-verifies it in the shipped UI, not just the token definition); confirm gold is
   never used for body text anywhere in the codebase (grep/audit for `Color.accentGold`
   usage on any `bodyRead`/`bodyUI`-styled text).
6. Verify no color-only meaning exists anywhere — explicitly re-check mood selection
   (file 00/13, labels must always be visible, not icon-only) and insight sentiment
   (file 15, if/when it renders sentiment) for a non-color signal (text label, icon,
   shape) alongside any color coding.
7. Verify full keyboard and Voice Control operability specifically for the journal
   composer (file 13) — this is called out as its own requirement distinct from general
   VoiceOver support; test tabbing through every control and issuing Voice Control
   commands against it.
8. Verify haptics and sound are never the sole carrier of information anywhere in the
   app — every haptic-carrying event (file 04's table) must have a corresponding visual
   state change (this duplicates file 04 step 8's own checklist item; re-verify it here
   as part of the full cross-cutting pass, since new haptic call sites may have been
   added in later files without re-checking this rule).
9. Build a repeatable accessibility audit checklist (a markdown or test-plan doc, not
   necessarily automated code) that maps every item above to a screen-by-screen pass/fail
   table, and re-run it any time a new screen is added — this is intended to be reused
   across the project's life, not a one-time pass.

## Key specs to honor
No spinners in the core loop. Empty states are invitations, never absences. Errors state
what-happened then what-to-do, in that order. Dynamic Type support through AX5, reflow
not truncate. Reversal always has a text label + burgundy indicator, VoiceOver reads
"{name}, reversed". Gold on void verified AA at used sizes; gold never for body text. No
color-only meaning anywhere, including mood selection and insight sentiment.

## Acceptance criteria
(from §21.1, accessibility-relevant subset, generalized to apply across all screens per
this file's cross-cutting scope)
- When VoiceOver is active on any card-bearing screen, then the card announces as
  "{name}, {orientation}" followed by the artwork description.
- When Reduce Motion is enabled anywhere in the app, then the equivalent cross-fade/
  static path runs with identical timing anchors and haptics to the full-motion path.
- Given any screen from files 05–17, when audited against the six-state checklist, then
  all six states are present and match their §6.10 specification — not defaulted or
  missing.
- Given Dynamic Type set to AX5, when any screen is rendered, then no text is truncated
  and the reveal screen specifically switches to a scrolling layout.
- Given the journal composer, when operated via keyboard-only or Voice Control, then
  every control (note field, mood selector, tags, save) is fully operable.

## Open decisions
None directly.
