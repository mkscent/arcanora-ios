# Data model & CloudKit

## PRD references
§11 Journal and data model, §16.2 Client architecture, §16.4 Sync behaviour and
conflicts, §16.6 What this costs and the exit path. `docs/PRD-reference.md` lines
~863–1207.

## Goal
Stand up the local-first persistence layer: the full entity schema, CloudKit private-
database sync via `NSPersistentCloudKitContainer`, a custom merge policy for journal
text, and a repository-protocol abstraction so feature code never touches CloudKit APIs
directly. Everything else in the app reads/writes through this layer.

## Prerequisites
File 00 (project must exist; no design-token dependency otherwise).

## Scope
In scope: full entity schema, SwiftData/Core Data model, CloudKit container config,
custom merge policy, repository protocols + concrete CloudKit-backed implementations,
local-only-mode detection. Out of scope: the insight engine's computation logic (file
15 — this file only stores `Insight`/`InsightRun` records), actual UI (later files),
StoreKit entitlement storage (file 16 owns `Subscription`).

## Data model touched
All of §11.2: `User · Profile · Preferences · Subscription · Deck · Card · CardMeaning ·
Spread · SpreadPosition · Reading · ReadingCard · AIConversation · AIMessage ·
JournalEntry · Mood · Tag · Insight · InsightRun · NotificationPreference ·
LearningProgress (V1.2) · Achievement (V1.1)`.

## Implementation steps
1. Choose SwiftData vs Core Data (PRD leaves this open — "SwiftData or Core Data").
   Recommend Core Data + `NSPersistentCloudKitContainer` for P0: SwiftData's CloudKit
   sync story is less mature for custom merge policies as of iOS 17, and §16.4 requires
   a *custom* `NSMergePolicy`, which Core Data supports directly. Record this choice in
   a short ADR comment at the top of `PersistenceController.swift`.
2. Model every entity from §11.2 in the `.xcdatamodeld`. For each entity, every record
   gets: a client-generated `UUID` primary key, `createdAt`, `modifiedAt` (both assigned
   on device, never server-assigned) — this is what keeps the model transport-agnostic
   per §16.6's exit path.
3. Enforce structural rules from §11.2 directly in the model/business layer:
   - `Reading` is immutable after completion — no setters exposed post-completion;
     corrections must create a new record.
   - `ReadingCard` denormalizes orientation and position at draw time (don't foreign-key
     into mutable `Spread`/`SpreadPosition` definitions for historical readings).
   - `Deck` is first-class even though only one deck ships in P0.
   - `CardMeaning` is keyed by `(deckID, locale)`, separate from `Card`, so alternate
     decks/locales (§18.4) need no schema change.
   - `InsightRun` records what was computed, when, and against what sample size, so an
     insight can be explained/audited later.
   - No entity references a server-side user ID anywhere — identity is the iCloud
     account. Analytics uses a separate, unlinked pseudonymous install ID (generate and
     store this here; file 18 governs its usage rules).
4. Configure `NSPersistentCloudKitContainer` against the **private** CloudKit database
   only (never shared/public). Enable remote change notifications.
5. Build `RepositoryProtocol`-style abstractions in `Arcanora/Data/Repositories/`
   (`ReadingRepository`, `JournalRepository`, `PreferencesRepository`, etc.) that feature
   code depends on via protocol, not concrete Core Data types. Concrete implementations
   live behind these protocols — this is the one layer that would need to change if a
   server sync adapter is ever added (§16.6 exit path), and it must be the *only* layer
   that changes.
6. Implement the custom `NSMergePolicy` (`JournalMergePolicy.swift`) for concurrent edits
   to journal note text: on conflict, retain **both** versions with a timestamped divider
   inserted into the note body — never last-writer-wins for note text. Apply the default
   Core Data merge behavior (last-writer-wins is acceptable) for everything else mutable:
   tags, mood, favourite/archive flags, preferences. Readings can't conflict since they're
   immutable.
7. Implement local-only-mode detection: check iCloud account status
   (`CKContainer.accountStatus`) at launch and on `NSUbiquityIdentityDidChange`; expose an
   observable `SyncStatus` (`.synced`, `.localOnly`, `.storageFull`, `.error`) that file 06
   (Home) and file 13 (Journal) can surface quietly. Do not block any UI on this check —
   local store is always source of truth, reads never wait on CloudKit (§16.2).
8. Respect CloudKit record limits: 1 MB per record with assets stored separately (use
   `CKAsset` for artwork, never inline). Chunk journal notes beyond 400 KB in the UI layer
   (soft warning, not a hard block) even though CloudKit's real ceiling is 1 MB.
9. Write a `PersistenceControllerTests.swift` covering: immutability enforcement on
   `Reading`, the custom merge policy under simulated concurrent edits, and repository
   round-trips for each entity.

## Key specs to honor
Private CloudKit database only — no public/shared database anywhere in P0. Every record:
client UUID + createdAt + modifiedAt, device-assigned. 1 MB CloudKit record cap; chunk
journal notes past 400 KB. Reading and ReadingCard are immutable post-completion.
CardMeaning keyed by (deck, locale). No server-side user ID on any entity.

## Acceptance criteria
(from §21.4, adapted to this layer's scope)
- Given a signed-in iCloud account, when a record is saved on device A, then it appears
  on device B without user action, and neither device blocks its UI awaiting sync.
- Given the same journal note edited offline on two devices, when both reconnect, then
  both versions are present with a timestamped divider — no note text is discarded under
  any sync path. **This case must have an automated test** (per §21.4, explicit
  requirement).
- Given a user not signed in to iCloud, when they use the app, then every read/write
  operation succeeds locally (local-only mode is exercised in file 06/13's UI, but the
  data layer must not throw or block regardless of iCloud state).
- Given iCloud storage is full, when a write occurs, then it commits to the local store
  and queues for sync — no write is dropped.
- Given the app is deleted and reinstalled with the same iCloud account, when it launches,
  then full history restores from CloudKit.

## Open decisions
None of §20's D-1…D-10 block this file directly, but D-8 (closed: no account system,
iCloud is identity) is assumed throughout — do not add a sign-up/sign-in step here.
