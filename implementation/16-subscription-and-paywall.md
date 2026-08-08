# Subscription & paywall

## PRD references
§13 Monetisation and unit economics (all subsections), §14 Paywall (all subsections).
`docs/PRD-reference.md` lines ~922–1054.

## Goal
Build the subscription entitlement system (StoreKit 2 + RevenueCat) and the paywall
screen — the product's primary revenue surface — designed to earn the subscription in
the open rather than manufacture urgency.

## Prerequisites
Files 06 (Home) and 07 (onboarding) — the paywall's trigger moments live inside flows
those files own.

## Scope
In scope: tier definitions/gating checks, StoreKit 2 + RevenueCat integration, receipt
validation, entitlement caching for offline, trial logic, paywall screen, trigger-moment
wiring, frequency capping.
Out of scope: the actual App Store Connect product configuration (external to this
codebase but must be coordinated), pricing A/B test infrastructure (flag as a follow-up,
don't over-build a generic experimentation framework here).

## Data model touched
`Subscription` (entitlement state, StoreKit-2-validated, keyed to App Store account —
per §16.1, this is server-validated, not stored in the user's CloudKit private database
the way readings/journal are).

## Implementation steps
1. Implement the free/premium capability matrix from §13.2 as a single source-of-truth
   `EntitlementGate.swift` that every other file's gating check (file 05's reading
   limits, file 09/10's AI limits, file 13's 30-day history limit, file 15/17/20's
   premium-only features) calls into — do not scatter tier-check logic across features.
   Capabilities: Daily Card (both tiers, forever), AI interpretation (free: 3 lifetime
   then 1/week; premium: fair use), AI follow-up (free: first reading only; premium: fair
   use), one-card readings (free: 3/week; premium: unlimited), three-card readings (free:
   1/week; premium: unlimited), advanced/custom spreads (premium only, V1.1), encyclopedia
   (both, complete — file 14 must NOT check this gate), journal entries (both, unlimited),
   history/search (free: 30 days; premium: complete), pattern insights (premium, V1.2),
   monthly reflection (premium, V1.2), export (premium, but free during deletion per file
   13), additional decks (premium, V1.1), widgets (premium, V1.2), cloud sync (premium
   only — confirm this against file 01/16.1: sync itself may need to be free-tier-limited
   even though CloudKit sync is architecturally "free" to the backend; this is a product
   gate, not a technical one, so implement it as an explicit capability check, not an
   infrastructure restriction).
2. Integrate StoreKit 2 for purchase flow + RevenueCat for cross-platform-agnostic
   receipt management and entitlement caching. Server-side receipt validation remains
   mandatory (§16.2) — never trust a client-only entitlement check for granting premium
   access.
3. Implement pricing per §13.3's launch values, with the test ranges noted as ranges to
   support via remote config, not hard-coded: Monthly $8.99 (test $6.99–$9.99), Annual
   $47.99/≈$4.00/mo (test $39.99–$59.99), Lifetime $99.99 launch-window-only if offered
   at all (see Open decisions — D-7). Trial: 7 days, payment-gated (see D-6). Default plan
   selection on the paywall: Annual, with its monthly-equivalent price stated honestly
   alongside it.
4. Implement offline entitlement handling: cached entitlement honored for 7 days offline,
   then degrades to free tier **without data loss** — confirm this degrade path never
   touches or deletes any `Reading`/`JournalEntry` content, only gates access to
   premium-only features/limits.
5. Build `PaywallView.swift` per §14.3: single scrolling sheet (no carousel, no video, no
   countdown, no fake scarcity, no strikethrough-against-a-price-that-never-existed);
   plan comparison legible without scrolling; Apple-required disclosures (trial length,
   price after trial, renewal terms, cancellation path, links to Terms/Privacy) all
   present and legible; "Restore purchases" visible without scrolling; a real 44×44pt
   close affordance present from the **first rendered frame** (not delayed, not hidden —
   PRD flags a delayed/hidden close button as a rejection risk and a trust cost); value
   expressed as capability ("Readings that remember every one before them"), never as a
   feature count ("40+ features").
6. Wire the four trigger moments from §14.2, each with its specified framing — implement
   as explicit call sites, not a single generic "show paywall" function that loses the
   context of why it's showing:
   - Post-onboarding (file 07, after first reading + interpretation + journal prompt) —
     primary moment, preceded by a preview of a locked insight so the value is concrete.
   - Free limit reached (file 05/09/10/13) — names the specific limit hit, never generic
     copy.
   - Locked feature tapped (any premium-gated entry point) — opens with that feature's
     value at the top, not a generic feature grid.
   - Profile → Subscription (user-initiated) — plain, comparative, no persuasion copy
     (this moment should visually/tonally differ from the other three).
7. Implement the frequency cap: a user who dismisses the paywall sees it at most twice
   more in the following 7 days, and only at a limit-reached or locked-feature moment —
   never on launch, never mid-reading, never mid-reveal, never after a crash, never more
   than once per session. Build this as a stateful cap tracked per-user (local + synced),
   not a per-session-only counter that resets on relaunch.
8. Confirm the two [DECISION D-6]/[D-7] items are reflected as explicit config, not
   hard-coded assumptions: gated-vs-non-gated trial and whether a lifetime tier exists at
   all — both should be toggle-able via remote config so the A/B tests referenced in §13.3
   and §20 can actually run without a re-release.

## Key specs to honor
Payment-gated 7-day trial converts ~40–55% vs. 15–25% non-gated (D-6's stated rationale —
also caps free-tier AI spend, which is otherwise unbounded across every trial start).
COGS target ≤12% of net revenue (§13.4 — this file's pricing/trial decisions directly
drive that number; coordinate with file 10's cost instrumentation). Frequency cap: max 2
more paywall views within 7 days after a dismissal, only at limit/locked moments. Close
button: real 44×44pt target, present from first frame, always.

## Acceptance criteria
(from §21.5)
- When a trial starts, then entitlement is granted only after server-side receipt
  validation.
- When the app is offline, then cached entitlement is honored for 7 days, after which the
  tier degrades to free without data loss.
- When the user taps Restore, then prior purchases restore on a fresh install with no
  account required beyond the original Apple ID.
- When a subscription lapses, then all journal entries and readings remain intact and
  visible within free-tier limits — nothing the user wrote is ever deleted for
  non-payment.
- When the paywall is dismissed, then it is not shown again in that session, and at most
  twice more within 7 days.
- Given the encyclopedia (file 14), when any tier accesses it, then no gating check from
  this file's `EntitlementGate` fires — encyclopedia access must be unconditional.

## Open decisions
[DECISION D-6] Payment-gated trial — recommendation: yes, 7 days gated, A/B the
alternative in month 2. Needed by week 10.
[DECISION D-7] Offer a lifetime tier? — recommendation: only in a capped launch window
with break-even explicitly modelled against inference cost. Needed by week 12. Do not
ship an uncapped lifetime tier under any circumstance — the PRD calls this out as a real
hazard against recurring AI inference cost.
