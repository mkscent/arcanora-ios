# Privacy & security controls

## PRD references
§17 Privacy, security and compliance (all subsections). `docs/PRD-reference.md` lines
~1209–1237.

## Goal
Build the user-facing consent, control, and deletion surfaces that make the CloudKit-
first architecture's privacy claim ("your journal is in your iCloud, and we cannot read
it") a genuine, verifiable product feature rather than a policy document — plus the
technical guarantees (zero-retention, no tracking, App Attest) that back it.

## Prerequisites
Files 01 (data model — deletion operates on it), 08 (AI context assembly — consent gates
its History/Journal layers), 13 (journal — deletion/export operate on it most heavily).

## Scope
In scope: AI personalization consent (granular, separately-declinable), Settings →
Privacy screen (with live payload example), master AI-personalization toggle, deletion
flows (single entry / all journal / everything), export-before-delete, App Store privacy
label inputs, age rating flag.
Out of scope: the safety classifier itself (file 11), the actual zero-retention gateway
implementation (file 10 — this file specifies the requirement and the user-facing
disclosure of it; file 10 implements the guarantee).

## Data model touched
Reads/writes a consent-state record (add to `Preferences` or a dedicated
`PrivacyConsent` entity if not already covered by file 01's schema — audit and fill the
gap if missing). Deletion operations touch every user-data entity from §11.2.

## Implementation steps
1. Build the AI-personalization consent flow: explicit, granular, and **separately
   declinable** for sending journal excerpts vs. reading history to the AI provider for
   personalization. Request it at the **first moment it would actually apply** (i.e. the
   first time file 08's history/journal gating would otherwise include one of these
   layers) — not buried in onboarding, and not requested speculatively before it's
   relevant. Declining must leave the entire app fully working; verify this by testing
   that file 08 correctly omits only the History and Journal layers when consent is
   declined, per file 08's own acceptance criteria.
2. Build `Settings → Privacy` as a genuine product surface, not a legal disclosure page:
   show in plain language exactly what leaves the device and when, **including a live
   example of a recent actual AI payload** the user's own account has sent (redact or
   summarize card/question content as appropriate, but make it real, not a generic
   sample). This is explicitly called out as something that "should be designed as [a
   selling point]" — treat its visual design with the same care as a marketing surface,
   not a boilerplate settings list.
3. Build a single master toggle: "Disable AI personalization entirely" — reverting the
   entire app to card-only interpretation (traditional meanings only, no AI layer at
   all). Confirm this toggle, when on, fully bypasses file 09/10's AI gateway calls, not
   just the history/journal context layers.
4. Confirm and document (in code comments referencing this file) the backend guarantees
   this UI is describing, so the claims stay true: zero-retention agreement + DPA with
   the model provider (confirmed in writing — this is a legal/ops checklist item file 10
   also references; flag ownership clearly so it isn't assumed done by either side by
   default), no training on user content under any consent state, AI gateway persists
   nothing beyond in-memory request duration, no third-party tracking/ad SDKs anywhere in
   the app, no ATT prompt (there is nothing to track), TLS 1.3 in transit, App Attest on
   all gateway calls (file 10 implements; this file's Privacy screen can reference it as
   a disclosed technical control).
5. Implement deletion flows, each independently reachable in Settings: delete a single
   journal entry, delete all journal content, delete everything (full account reset).
   Each flow **automatically offers export first** (file 13's export function) before
   proceeding — this is in-app only, no support ticket required (App Store requirement).
   On confirmation: purge the local store and the CloudKit private zone. Tell the user
   plainly, in the deletion-confirmation copy, what this does and does NOT cover — it
   removes data from the app and the user's iCloud, but may persist in the user's own
   device backups or iCloud backup rotation until those age out on Apple's schedule, not
   this app's. State this honestly rather than glossing over it. There is no server-side
   deletion request to process, because there is no server-side copy of this data
   (confirm this is literally true given files 01/16's architecture — `Subscription`
   entitlement data is the one exception living outside CloudKit, via
   StoreKit/RevenueCat; scope this deletion flow's copy accordingly if entitlement
   records aren't part of what's being purged here).
6. Confirm no administrative access path to user content exists anywhere in the
   codebase/infra — this should be stated plainly in the Privacy screen ("we cannot read
   your journal") rather than described as an access-control policy, since the accurate
   claim is that there is no data to access, not that access is merely restricted. Audit
   file 10's gateway and any support/debug tooling for a code path that could log or
   surface prompt/response content, and remove it if found — this is a hard requirement,
   not a nice-to-have.
7. Feed App Store privacy label inputs from this file's actual implementation (no
   tracking SDKs, no ad SDKs, no data sale, no ATT prompt) — this should produce an
   unusually clean privacy label; confirm the label submitted to App Store Connect
   matches what this file actually built, not a template.
8. Flag the age-rating assumption ([ASSUMPTION] 17+, occult themes + open-ended AI
   conversation) for confirmation against current App Store guidelines before submission
   — this file doesn't resolve it, just carries the flag forward to whoever handles
   submission.
9. Audit App Store metadata strings this file's surfaces touch (Privacy screen copy,
   consent screens) against the prohibited-word list from §17.4: avoid "predict",
   "fortune", "psychic", "spiritual guidance" — this is really a file-9/marketing
   concern, but any copy this file writes must also comply.

## Key specs to honor
Consent for journal excerpts and reading history must be separately declinable, not a
single bundled toggle. Deletion: in-app, no support ticket, local store + CloudKit
private zone purged on confirmation, export offered automatically first. No third-party
tracking/ad SDKs, no ATT prompt anywhere in the app. TLS 1.3 in transit. Age rating
17+ is an [ASSUMPTION], not settled.

## Acceptance criteria
(from §21.4, consent/privacy-relevant clause)
- When the user declines AI personalization consent, then no journal or history content
  leaves the device, and interpretation continues using the reading and profile layers
  only (cross-reference file 08's test for the technical enforcement; this file owns the
  UI that sets that consent state).
- Given the deletion flow for "delete everything," when confirmed, then the local store
  and CloudKit private zone are purged, and the confirmation copy correctly states what
  is and isn't covered (device/iCloud backup rotation is out of this app's control).
- Given the Settings → Privacy screen, when opened, then it displays a live example of an
  actual recent AI payload from the user's own account, not placeholder/generic text.
- Given the master AI-personalization toggle is off, when any reading is drawn, then no
  network call to the AI gateway occurs at all (not just a context-layer omission).
- Given the app's third-party SDK manifest, when audited, then it contains no tracking or
  advertising SDKs.

## Open decisions
None from §20 directly gate this file, but its Privacy-screen copy and consent framing
depend on files 08/10's technical guarantees being actually true before this file's UI
claims can be honestly shipped — treat this as a hard sequencing dependency, not just a
suggested order.
