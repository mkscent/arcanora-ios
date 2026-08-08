# Card content pipeline

## PRD references
§12 Content and artwork, §11.2 (`CardMeaning` schema), §16.1/§16.3 (Content API,
backend division of responsibility). `docs/PRD-reference.md` lines ~882–921, ~1106–1120,
~1157–1163.

## Goal
Define the bundled content format for all 78 cards' authored text and artwork, and the
client-side loader/updater that treats content as a versioned, delta-updatable bundle
rather than hard-coded strings. This file does NOT produce the actual authored content
(that's a writer/illustrator deliverable per §12) — it builds the pipeline that content
flows through.

## Prerequisites
File 01 (the `CardMeaning`, `Card`, `Deck` entities must exist in the schema).

## Scope
In scope: JSON schema for card content, bundled-JSON loading at first launch, delta
update mechanism against a versioned manifest, artwork asset handling (`CKAsset` +
local cache), placeholder/lorem content generation so downstream files (03, 05, 06, 14)
can be built and tested before real content is ready.
Out of scope: writing the actual 78×11 content fields (contracted tarot writer per §12.1
— [DECISION D-4]), sourcing/licensing final artwork ([DECISION D-5]), the server-side
Content API implementation (file 09 — this file is the *client* consumer of it).

## Data model touched
`Card`, `CardMeaning`, `Deck`, `Spread`, `SpreadPosition`.

## Implementation steps
1. Define the JSON schema for one card's content, matching the `CardMeaning` fields in
   §11.2/§12.1 exactly: `keywords`, `uprightMeaning`, `reversedMeaning`, `love`, `career`,
   `money`, `personalGrowth`, `spirituality`, `symbolism`, `longDescription`,
   `artworkDescription` (VoiceOver — §6.11, required, not optional), `element`,
   `astrologicalAssociation`, `numerology`, `relatedCards`. Key every record by
   `(cardID, deckID, locale)`.
2. Create `Arcanora/Content/CardContent.schema.json` and a matching `Codable` Swift
   struct (`CardMeaningPayload`) that decodes it 1:1.
3. Generate placeholder content for all 78 cards (Major + Minor Arcana, 4 suits × 14) as
   bundled JSON under `Arcanora/Content/Bundled/v0/`, using clearly-marked placeholder
   text (e.g. "[PLACEHOLDER] Upright meaning for The Fool") so no one mistakes it for
   shippable copy, but real enough in structure/length to catch layout bugs (68-char
   measure, VoiceOver string length, etc.) in later files. Include the ~200 reflection
   prompts pool (§9.5/§7.4) as a separate `ReflectionPrompts.json`.
4. Build `ContentLoader.swift`: loads the bundled JSON into the `Card`/`CardMeaning`
   entities on first launch (idempotent — safe to re-run), keyed against a bundle
   `contentVersion` stored in `UserDefaults` or a lightweight `ContentManifest` entity.
5. Build `ContentUpdateService.swift`: on launch (and periodically), fetches a version
   manifest from the Content API (file 09's endpoint — stub the URL/client behind a
   protocol so this file can be built and tested against a local fixture before file 09
   exists), compares to the locally stored version, and downloads only changed records
   (delta, not full re-download). New locales or decks ship this way with no app release,
   per §18.4.
6. Handle artwork: store artwork as image assets referenced by filename per card; large
   original files live in CDN/bundle, not inline in CloudKit records (`CKAsset` only for
   any artwork that needs to sync — most artwork should NOT sync via CloudKit at all,
   since it's shared static content, not user data; it ships via the app bundle + Content
   API, not the user's private CloudKit database). Cache downloaded delta-artwork to disk
   with a simple LRU or size cap.
7. Wire `Spread` and `SpreadPosition` as data records too (not hard-coded Swift), seeded
   from the same content bundle — this directly enables file 03's requirement that new
   spreads ship without a code release. Seed the 6 P0 spreads from §8.3 (see file 03 for
   the exact list).
8. Write a content-integrity check that runs in debug builds / CI: every `Card` has a
   corresponding `CardMeaning` for the active locale, every field is non-empty, every
   `artworkDescription` is present (VoiceOver requirement is P0, not optional).

## Key specs to honor
78 cards × 11 prose fields ≈ 860 written pieces (real content, not this file's concern,
but the schema must have all 11 fields with no gaps). ~200 reflection prompts. VoiceOver
`artworkDescription` is P0 for all 78 cards, not deferred. `CardMeaning` must be
locale-keyed from day one (§18.4) even though only one locale ships at launch. Content
updates must be deliverable over-the-air without an app binary release (versioned
manifest + delta fetch). Trademark constraint (§12.2): nothing in this pipeline may use
"Rider-Waite" as a deck name/identifier — use "Smith-Waite" or "classic 78-card
tradition" in any user-facing or metadata string this pipeline touches.

## Acceptance criteria
- Given a fresh install, when the app first launches, then all 78 cards and their
  `CardMeaning` records are loaded from the bundle with zero network dependency.
- Given a new content version is published server-side, when `ContentUpdateService` runs,
  then only changed records are downloaded (verify via request/byte-count assertion in a
  test against a fixture manifest), not the full 78-card set.
- Given the content-integrity check, when run against the placeholder bundle, then it
  passes with zero missing fields — proving the schema is complete even before real
  copy exists.
- Given a card's `artworkDescription`, when read by VoiceOver (tested in file 19), then a
  non-empty, card-specific string is available for all 78 cards.
- Given the deck name appears anywhere in this pipeline's output strings, when checked,
  then it never reads "Rider-Waite".

## Open decisions
[DECISION D-4] Human-authored vs AI-generated card content — recommendation is AI-
drafted, human-edited by a named tarot writer; this file's placeholder content must be
fully replaced before P0 ships, not shipped as-is.
[DECISION D-5] Commissioned artwork vs restored public-domain scans — sets the artwork
asset pipeline's real inputs; this file's asset-handling code should work identically
regardless of which option is chosen, since both resolve to "image files keyed by card
ID."
