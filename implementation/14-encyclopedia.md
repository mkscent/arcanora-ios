# Encyclopedia

## PRD references
§7.7 Encyclopedia, §13.2 (free-tier: complete access). `docs/PRD-reference.md`
lines ~636–640.

## Goal
Build the 78-card encyclopedia — the app's acquisition and SEO surface, fully free and
fully offline-capable, styled as long-form editorial content rather than a spec sheet.

## Prerequisites
File 02 (card content pipeline — this screen is a pure read/browse surface over that
data).

## Scope
In scope: browse (arcana/suit/search), card detail page, "Read with this card" entry
point, Favourite action, offline availability.
Out of scope: "Learn this card" lessons/mastery (V1.2, not this file), any gating logic
(this section stays free in full — do not add paywall checks here).

## Data model touched
Reads `Card`, `CardMeaning` (file 01/02). Writes a favourite flag (confirm whether this
lives on a lightweight `Favourite` join or a flag on a user-scoped wrapper entity — reuse
whatever pattern file 01 established for `JournalEntry.favourite`, keep it consistent).

## Implementation steps
1. Create `Arcanora/Features/Encyclopedia/EncyclopediaBrowseView.swift`: three browse
   modes — by Major Arcana, by suit, and by search — presented as a grid of
   `CardFaceView` instances at the standard 1:1.72 aspect ratio (file 00) with names
   beneath. The artwork itself is the primary navigation surface, not a text list.
2. Build `CardDetailView.swift` as a long-form editorial page, not a spec sheet, in this
   order: artwork (large), name, a serif essay-style description (`longDescription` from
   `CardMeaning`), then upright and reversed meanings, then contextual meanings (love,
   career, money, growth, spirituality) as clearly labelled subsections, then symbolism,
   element, astrology, numerology, and related cards (rendered as tappable links to their
   own detail pages).
3. Use `Reading serif` (New York, file 00's `bodyRead` token) for all long-form text on
   this page — this is explicitly called out in the PRD as a quality decision, not a cost
   compromise; do not substitute a different font for "efficiency."
4. Implement actions on the detail page: **Read with this card** (starts a `ReadingFlowView`
   session, file 05, pre-seeded to draw this specific card rather than a random one —
   confirm with file 03's `DrawEngine` API whether it needs a "forced card" mode for this
   specific, deliberately non-random use case, and make sure this path is clearly
   distinguished from the fair-random draw path everywhere it's logged/displayed, so it's
   never confused with an actual reading for pattern-engine purposes in file 15),
   **Favourite** (toggle, persisted), and **Learn this card** (V1.2 — render as visibly
   disabled/coming-soon in P0, do not build the lesson content behind it yet).
5. Ensure full offline availability once artwork is downloaded — this screen must never
   show a network-dependent loading state for content already cached via file 02's
   content pipeline. Confirm this is testable by disabling network in a test/manual QA
   pass and browsing the full 78-card set.
6. Confirm this section has **zero gating logic** anywhere — full encyclopedia is free
   for every tier, deliberately, because gating it "would raise conversion marginally and
   raise uninstalls considerably" per the PRD. This is a specific instruction not to add
   a paywall check here even if a generic "is this premium" pattern exists elsewhere in
   the codebase — audit for accidental inheritance of gating logic from shared
   components.
7. Wire related-card links (`relatedCards` field) to navigate within the encyclopedia
   without leaving the tab context (push, not a modal).

## Key specs to honor
Card grid uses the fixed 1:1.72 aspect ratio from file 00, no exceptions. Long-form text
uses the Reading serif token, not UI sans. Fully offline once artwork is cached. Fully
free on every tier — no gating. "Read with this card" seeds a specific card into a real
reading flow, and that read should be distinguishable in reading records from a genuine
random draw (relevant to file 15's statistical integrity — a "Read with this card"
session must not be counted as a random draw when computing card-frequency insights).

## Acceptance criteria
Derived (§21 doesn't cover the encyclopedia directly):
- Given the app is fully offline, when the user browses the encyclopedia, then all 78
  cards and their full detail content render with no network dependency or loading
  state.
- Given any user tier (free or premium), when they open any card's detail page, then all
  content sections render — no locked/blurred sections anywhere in this feature.
- Given a card's related-cards list, when a link is tapped, then it navigates to that
  card's detail page within the Learn tab, not via a modal.
- Given a "Read with this card" session, when the resulting `Reading` is inspected, then
  it is flagged/distinguishable from a random draw so file 15's insight engine can
  exclude it from frequency-based statistics.

## Open decisions
None directly, though this file's content quality is fully dependent on files 02/12's
resolution of [DECISION D-4] (authored content) and [DECISION D-5] (artwork) — this
screen cannot ship real content until those resolve, even though its code can be built
against placeholder content now.
