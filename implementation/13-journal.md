# Journal

## PRD references
§7.6 Journal, §11.1 Journal requirements, §16.4 (custom merge policy — consumed here),
§17.2 (Face ID lock — implemented here, governed by file 18). `docs/PRD-reference.md`
lines ~629–635, ~863–870.

## Goal
Build the Journal tab: timeline, composer, entry detail, search/filter, and the
privacy affordances that make this the account's most trust-sensitive surface.

## Prerequisites
Files 01 (data model + merge policy), 05 (reading flow — composer opens from its
interpretation screen).

## Scope
In scope: timeline, composer sheet, entry detail, search/filter, Face ID lock toggle,
free-tier history truncation, export trigger point (file 18 may own the actual export
generation logic if it's shared with account-deletion export — coordinate).
Out of scope: the account-deletion flow itself (file 18), standalone journal entries
without a reading (V1.1 — do not build in this pass).

## Data model touched
Creates/edits `JournalEntry` (reading reference, timestamp, question, spread, cards with
positions/orientations, AI interpretation, conversation transcript, user note, mood,
tags, favourite flag, archive flag). Reads `Reading`, `AIConversation`.

## Implementation steps
1. Create `Arcanora/Features/Journal/JournalTimelineView.swift`: entries grouped by
   month with a large serif month header. Each row shows card thumbnail(s), date,
   question or first line of the note, and a mood dot. Rows must read as quiet/diary-like
   — explicitly not dashboard-styled (no stat chips, no counters on rows).
2. Build the composer as a sheet (`JournalComposerSheet.swift`) opened from file 05's
   interpretation screen "Save to journal" action: free-text note (serif, auto-focused on
   open, no character limit, no counter UI), mood selector (file 00's
   `MoodSelectorShell`, optional, always-labelled), tags input. The reflection question
   from the reading appears above the note field as **context**, not pre-filled inside
   the field as deletable text (i.e., the question is a label/header, and the note field
   itself starts genuinely empty unless the user typed something during the reading).
3. Implement optimistic save: the sheet dismisses in **under 100ms perceived** — write to
   the local store synchronously/immediately, dismiss, and let CloudKit sync happen fully
   in the background. Do not block the dismiss on any network call.
4. Build `JournalEntryDetailView.swift`: full reading (cards, positions, question,
   interpretation, conversation transcript including any clarification cards flagged
   from file 12) with the note inline and editable in place.
5. Implement search across notes, questions, card names, and tags — must return within
   200ms for a local corpus of 1,000 entries (test against a seeded fixture of that size,
   not just a handful of records). Implement filters: date range, card, spread, mood,
   favourites.
6. Wire the custom merge policy from file 01 specifically to this feature's edit path —
   when a note is edited, ensure writes go through the repository layer that applies
   `JournalMergePolicy`, not a raw Core Data save that could bypass it.
7. Build privacy affordances directly in the UI, not buried in Settings: a lock indicator
   in the Journal tab header, and a Face ID/passcode lock toggle for the whole tab. When
   locked: require biometric (with passcode fallback) to view the tab; exclude journal
   content from the app-switcher snapshot while locked (use
   `UIApplication`'s privacy-screen / view-hiding technique on background transition).
8. Implement the free-tier history/search limit: unlimited entries always, but history
   and search visibility limited to the last 30 days on free tier — entries older than 30
   days remain visible in the list but with a legible lock state (never simply hidden/
   absent), tapping opens the paywall naming this specific limit (file 16).
9. Implement the local-only-mode first-save messaging (coordinates with file 01/07): if
   the user isn't signed in to iCloud, show the "Your readings are saved on this device.
   Sign in to iCloud to keep them across devices" message exactly once, at the very first
   journal save — never again after that, and only ever as a quiet indicator thereafter.
10. Implement deletion (single entry / all journal content / everything — the last two
    likely shared with file 18's account-level deletion flow, coordinate on a shared
    `DeletionService`): purge from primary storage within 24 hours; this must be true and
    testable, not just a UI-level removal.
11. Implement export (Markdown + PDF, generated entirely on device from the local store,
    not a JSON dump) as a Premium feature per §13.2 — but this same export path must also
    be reachable free, automatically offered, during account deletion (file 18 triggers
    it; this file provides the generation function it calls).

## Key specs to honor
Composer dismiss: <100ms perceived, optimistic local write, background sync. Search:
<200ms for 1,000-entry local corpus. Delete: purged from primary storage within 24 hours,
from backups within 30 days (backup timeline is Apple's, stated honestly in copy, not
enforced by this app). Free tier: unlimited entries, 30-day history/search visibility
limit. Export: Markdown + PDF, on-device generation, premium feature but free during
account deletion.

## Acceptance criteria
(from §21.3)
- When the user saves a note, then the composer dismisses in under 100ms perceived, with
  the write committed locally and synced in the background.
- When the same entry is edited offline on two devices, then both versions are retained
  with a timestamped divider — no note text is discarded. **This case must have an
  automated test.**
- When the user searches, then results cover notes, questions, card names, and tags, and
  return within 200ms for a local corpus of 1,000 entries.
- When the user deletes an entry, then it is removed from primary storage within 24
  hours and confirmed in the UI immediately (UI confirmation is immediate even though
  physical purge may complete asynchronously within the 24h window — make this
  distinction clear in the implementation, don't conflate "marked deleted" with "purged").
- When the Journal tab is locked and Face ID fails, then a passcode fallback is offered
  and no journal content is visible in the app switcher snapshot.
- When a free user opens history older than 30 days, then entries are visible but
  truncated with a legible lock state, never absent.

## Open decisions
None directly, though the local-only-mode first-save messaging (step 9) is tied to the
[ASSUMPTION] flagged in file 07 about Sign-in-with-Apple timing — confirm that assumption
hasn't been superseded by a post-launch A/B result before finalizing this copy moment.
