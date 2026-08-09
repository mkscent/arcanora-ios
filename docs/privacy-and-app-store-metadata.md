# Privacy & App Store metadata (file 18, steps 6–9)

This file records the code audit, App Store privacy label inputs, the age-rating flag, and
the prohibited-word audit that implementation file 18 (`implementation/18-privacy-and-
security-controls.md`) requires alongside its in-app work (`Arcanora/Features/Privacy/`).
PRD source: §17 (`docs/PRD-reference.md` lines ~1209–1237).

## 1. Code audit: no administrative access path to user content (step 6)

**Finding: none exists in this codebase.** Specifically checked:

- **Networking surface.** The only `URLSession` usage in the app is
  `Arcanora/Content/Services/ContentAPIClient.swift`'s `RemoteContentAPIClient`, which is
  read-only (`fetchManifest`/`fetchRecordData` — GET requests for bundled tarot content:
  card meanings, spreads). It sends no user data and, per its own doc comment, is not yet
  called anywhere in the app. There is no other network client in the codebase.
- **AI gateway (file 10).** Not implemented in this repository at all — `docs/ai-gateway/`
  is contract documentation and dummy fixtures only, per the user's explicit instruction
  for files 09–11. There is no server code, no logging path, and no debug tooling here that
  could surface prompt/response content, because there is no live gateway here to audit.
  The zero-retention/no-logging requirement (§17.1) is a requirement *on* file 10's future
  real implementation, not something this codebase can violate today.
- **RevenueCat integration** (`Arcanora/Subscription/RevenueCatEntitlementService.swift` —
  file 16's single SDK-boundary file) only exchanges entitlement/purchase state
  (tier, expiry, product IDs) with RevenueCat. It never touches `Reading`, `JournalEntry`,
  or any other content entity.
- **No debug/admin surface.** Searched for admin/debug/backdoor/internal-tool naming
  conventions across `Arcanora/` — the only match is this feature's own Privacy-screen copy
  describing the *absence* of such a path, not an actual one.
- **No content logging.** Searched for `NSLog`/`print` calls referencing note, question,
  journal, content, or payload fields — none exist.

**Conclusion:** "We cannot read your journal" (`PrivacyView.swift`) is accurate as a
statement about how the system is built today. This must be re-audited whenever file 10
gets a real implementation, since that is the one surface where user content genuinely
leaves the device.

## 2. Backend guarantee ownership (step 4)

The Privacy screen (`PrivacyView.swift`) discloses guarantees — zero-retention, no
training, nothing logged — that depend on a **zero-retention agreement + DPA signed with
the model provider**. That is a legal/ops sign-off, not something either this file or file
10 can complete in code. `docs/ai-gateway/README.md` already lists "DPA/zero-retention
contractual sign-off with the provider" under its own out-of-scope section. As of this
file, **ownership of getting that agreement signed is unassigned** — flagging this
explicitly per step 4's instruction, so it isn't assumed done by either side by default.
Do not ship the real file 10 gateway without it; the Privacy screen's claims become false
otherwise.

## 3. App Store privacy label inputs (step 7)

Derived directly from what this codebase actually contains, not a template:

| Question | Answer | Basis |
|---|---|---|
| Third-party tracking SDKs | None | No analytics/attribution SDK anywhere in the app target |
| Third-party advertising SDKs | None | No ad SDK anywhere in the app target |
| Data sold to third parties | No | No data leaves the device except the consented AI path (file 10, not yet live) and RevenueCat purchase validation |
| App Tracking Transparency prompt | Not shown | Nothing in the app tracks across apps/websites — there is nothing an ATT prompt would gate |
| Data linked to identity | Purchase history only (RevenueCat/App Store, for entitlement) | Readings/journal are CloudKit-private and never associated with any Arcanora-controlled identity |
| Data used for tracking | None | See above |

This is the "unusually clean" label §17.1/§17.4 anticipate. **Whoever fills in App Store
Connect must confirm the submitted label matches this table** — this doc doesn't submit
anything itself.

## 4. Age rating (step 8)

**[ASSUMPTION] 17+** — carried forward from `docs/PRD-reference.md` §17.4, unresolved.
Rationale given there: occult themes plus open-ended AI conversation. This file does not
resolve it; confirm against current App Store guidelines before submission.

## 5. Prohibited-word audit (step 9)

§17.4's list: avoid "predict", "fortune", "psychic", "spiritual guidance" in metadata,
and — per this file's own scope — in any copy this file wrote.

Audited: `Arcanora/Features/Privacy/PrivacyView.swift`, `AIConsentPromptView.swift`,
`DataDeletionView.swift`, and their view models. **Clean — none of the four terms appear.**
This is app copy, not App Store listing copy (title/subtitle/keywords), so it only closes
this file's own slice of the requirement; the listing itself is a separate, later exercise
per §17.4's "keyword and competitive metadata research redone in the two weeks before
submission."

## 6. Subscription data is not part of this app's deletion scope (§17.3 cross-check)

`Subscription` is the one entity that lives outside CloudKit (StoreKit/RevenueCat, file
16). `FullAccountDeletionService` (`Arcanora/Data/Repositories/
FullAccountDeletionService.swift`) clears the local `Subscription` cache row as part of
wiping the `User` singleton, but this **does not cancel a real subscription** — that's
managed by Apple, not this app, and `DataDeletionView`'s confirmation copy says so
explicitly rather than implying otherwise.
