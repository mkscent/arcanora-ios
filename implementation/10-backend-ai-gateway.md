# Backend AI gateway

## PRD references
§16.3 Backend (AI gateway + abuse control), §9.3 Model tiering, §9.4 Rate limits,
§13.4 AI cost budget. `docs/PRD-reference.md` lines ~1157–1166, ~742–783, ~1000–1031.

## Goal
Build the stateless AI gateway: receives a client-assembled context payload (file 08),
applies the safety layer (file 11), routes to the correct model tier, streams the
response back, and logs cost — while retaining zero content after the response is sent.
This is a launch-blocking piece of infrastructure, not an optional hardening pass —
without App Attest gating it is an open proxy to a paid inference API.

## Prerequisites
File 08 (defines the exact payload shape this gateway consumes).

## Scope
In scope: request handling, model-tier routing, SSE streaming, App Attest verification,
rate limiting (free/premium/abuse tiers), cost/token logging, zero-retention guarantee.
Out of scope: the safety classifier logic itself (file 11 — this file calls into it and
enforces its verdicts), the client-side context assembly (file 08), subscription
entitlement source of truth (file 16 — this gateway only reads entitlement tier, via
RevenueCat app user ID, to apply the correct rate limit).

## Data model touched
None from §11.2 — stateless, no user data persisted here by design (§16). Logs only:
token counts, model tier, latency, cost, App Attest key ID, RevenueCat app user ID.
Never logs prompt/response content.

## Implementation steps
1. Stand up a single stateless service, `POST /v1/ai/interpret` (and
   `POST /v1/ai/followup` for conversation turns), accepting file 08's payload shape over
   HTTPS/TLS 1.3.
2. **App Attest is a launch blocker, not optional.** Require a valid Apple App Attest
   assertion on every request, binding it to a genuine, unmodified app instance on real
   hardware. Reject any request without a valid assertion **before any model call is
   made** — this must be the very first check in the request path, ahead of even parsing
   the payload body if feasible.
3. Rate-limit on the App Attest key ID **plus** the RevenueCat app user ID (so a single
   device can't be trivially multiplied, and a single paid account can't be trivially
   shared across attest keys without both signals agreeing). Implement the three tiers
   from §9.4 exactly:
   - Free: 3 AI interpretations lifetime, then 1 per week. At limit → respond with a
     structured "paywall with context" signal the client (file 05/16) can render as the
     specific-limit-reached paywall trigger — do not just return a generic 429.
   - Premium: 40 interpretations + 200 follow-up messages per month, as a **soft**
     ceiling. At the ceiling, do not block — silently downgrade the request to the small
     model tier (§9.3) and respond normally. Never surface this downgrade to the user
     (marketing says "unlimited readings," never "unlimited AI" — this silent-downgrade
     behavior is what makes that claim true without lying).
   - Abuse threshold: 3× the premium ceiling in a month → flag for manual review and
     apply hard rate-limiting (this is the one case where blocking/erroring is
     appropriate).
4. Implement model-tier routing per §9.3's table — the gateway must know, per request
   type, which tier to call:
   - Daily Card interpretation → small model.
   - Journal tagging/classification/safety pre-screen → small model.
   - One/three-card contextual interpretation → mid model (the core quality moment —
     do not under-invest here to save cost).
   - Follow-up conversation → mid model.
   - Monthly reflection (V1.2, file 15) → large model.
   Traditional card meanings are never routed here at all — they're authored content
   served by file 09, zero AI cost, zero risk.
5. Run the safety layer (file 11) on both input (before the model call) and output
   (screening generated text before it streams to the client) — wire the gateway to call
   into file 11's classifier at both points, and honor its escalation verdicts (e.g.
   suppress interpretation entirely on self-harm signals — this must work even for a
   free user with zero remaining allowance; never gate crisis-response behind a paywall
   check).
6. Implement SSE streaming for both endpoints — token-by-token, matching file 05's
   rendering contract (soft cursor, no re-flow). Hard timeout at 20s; on timeout, the
   gateway should have already streamed partial text if any arrived, and the client
   retains it per file 05's partial-state handling.
7. **Zero-retention enforcement**: hold request payloads in memory only for the duration
   of the call; never write prompt/response content to disk, logs, or any persistent
   store. Log **only** token counts, model tier, latency, and cost, keyed to the App
   Attest identifier — never to user content, never to anything that could be joined back
   to a specific reading or journal entry.
8. Structure prompts so the shared prefix (System + Card reference layers from file 08)
   leads every request to the model provider, enabling provider-side prefix caching —
   confirm the chosen provider actually supports this and measure the cost delta.
9. Instrument cost per request from day one: log token counts and model tier against
   every call, and expose blended COGS per subscriber as a dashboard metric alongside
   retention (§13.4 — this is explicitly called out as a first-class metric, not a
   nice-to-have).
10. Confirm the zero-retention agreement and DPA are in place with the model provider in
    writing before this gateway goes live against real traffic (this is a legal/ops
    checklist item file 18 also references — flag it here since this file is where the
    technical guarantee must match the contractual one).

## Key specs to honor
Implied blended cost ceiling per call ≈ $0.0175 (validate against real provider pricing
before locking tiers — do not hard-code this as a business rule, treat it as a budget to
monitor against). Free-tier inference per install ≈ $0.02 (3 lifetime interpretations).
COGS target: ≤12% of net revenue (≤$0.56/subscriber/mo), assumed median usage 12
interpretations + 20 follow-ups = 32 calls/mo. Payload budget 1,500–3,000 input tokens
(from file 08) — validate against real traffic in week 15. App Attest required on
**every** call, checked before any model call. Rate limits: free 3 lifetime then 1/week;
premium 40 interpretations + 200 follow-ups/month soft ceiling; abuse at 3× premium.

## Acceptance criteria
(from §21.2 and §21.4, gateway-relevant subset)
- When the input classifier detects self-harm signals, then no tarot interpretation is
  generated, the support response is shown instead, and this path is available to free
  users regardless of remaining allowance.
- When an AI gateway request arrives without a valid App Attest assertion, then it is
  rejected before any model call is made.
- When a free user exhausts their AI allowance, then the response signals the specific
  limit reached, for the client to render as a named-limit paywall trigger.
- Given a premium user reaches their monthly soft ceiling, when they make another
  request, then it succeeds via the small model tier with no visible degradation
  messaging to the user.
- Given any completed request, when the gateway's logs are inspected, then they contain
  only token counts/tier/latency/cost/identifiers — never prompt or response content.
- Given a key exceeds 3× the premium ceiling, then it is flagged for manual review and
  further requests are hard rate-limited.

## Open decisions
None directly, though this file's cost assumptions depend on §13's pricing decisions
(D-6, D-7) being finalized to validate the COGS-target math stays accurate.
