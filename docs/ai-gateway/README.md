# AI gateway — contract & sample responses

Reference for implementing `implementation/10-backend-ai-gateway.md` as a standalone
service, same treatment as `docs/content-api/` for file 09: no app code touched, no
gateway code written here — this is the wire contract plus dummy fixtures to build and
test the real gateway against, and for the eventual client integration to be written
against later.

Client-side code that already exists and defines the shape this gateway must satisfy the
other side of:
- `Arcanora/AI/ContextAssembly/AIRequestPayload.swift` — the 6-layer payload (`system`,
  `cardReference`, `reading`, `userProfile`, `history?`, `journal?`) file 08 assembles
  client-side. This is the request body.
- `Arcanora/Features/Reading/AIInterpretationClient.swift` — the protocol the real client
  will eventually implement: `streamInterpretation(request:) -> AsyncThrowingStream<String, Error>`.
  Currently backed by `UnavailableAIInterpretationClient`, which fails immediately by
  design (§6.7 — a missing AI response must degrade to a valid tarot reading, not a fake
  one). Building the real `RemoteAIInterpretationClient` against this contract is
  explicitly deferred, not part of this pass.
- `Arcanora/Features/Reading/ReadingFlowViewModel.swift`'s `blockedByAllowance` /
  `.limitReached(message)` — the client-side hook the paywall-signal response below is
  designed to drive.

Scope, non-functional requirements (App Attest, rate limiting, zero retention, cost
targets) are fully specified in `implementation/10-backend-ai-gateway.md` — this doc only
nails down the wire format.

## Base URL

```
https://ai.arcanora.invalid/v1
```

(Same `.invalid` placeholder convention as the content API — swap for the real deployed
host.)

## Transport model

Every accepted request upgrades to `Content-Type: text/event-stream` and returns
`200 OK`, even when no model call ends up happening — the **first event on the stream**
tells the client which branch occurred. This keeps client-side parsing uniform (always
read SSE until a terminal event) instead of branching between plain-JSON and SSE
depending on which policy path fired.

Two classes of rejection happen *before* the stream even opens, as plain (non-SSE) JSON
with a real HTTP status, because they mean "this request never gets to try again the same
way," not "this request got a policy verdict":
- **401** — missing/invalid App Attest assertion. Must be rejected before any other
  processing, including body parsing if feasible (step 2 of the implementation brief).
- **429** (abuse) — key is at 3× the premium ceiling, hard rate-limited pending manual
  review. Distinct from the soft free/premium paywall signal below, which is a normal,
  expected, non-abusive state and therefore rides the SSE channel instead.
- **400** — malformed payload (missing required layer, unrecognized `requestType`, etc.)

## Request body

`POST /v1/ai/interpret` and `POST /v1/ai/followup` both take this shape. `requestType`
drives model-tier routing (§9.3); `followup`-only fields are omitted for `interpret`.

```jsonc
{
  "requestType": "oneCardContextual", // see requestType enum below
  "payload": {
    // exactly AIRequestPayload.orderedLayers's 4 required + 2 optional fields
    "system": "...",
    "cardReference": "...",
    "reading": "...",
    "userProfile": "...",
    "history": null,   // omitted (null) unless file 08's gating passed
    "journal": null    // omitted (null) unless gating passed AND consent granted
  },
  "conversationId": null,       // followup only: groups turns for context
  "priorMessages": []           // followup only: prior turns in this conversation
}
```

`requestType` enum (drives §9.3 model-tier routing — see table below):
`dailyCard`, `oneCardContextual`, `threeCardContextual`, `journalTagging`,
`safetyPreScreen`, `followupConversation`, `monthlyReflection` (V1.2, file 15 — accepted
by the contract now, not expected to be sent by any client before then).

Required headers on every request:

| Header | Purpose |
|---|---|
| `X-Apple-AppAttest-Assertion` | Per-request assertion binding to genuine hardware (step 2) — checked first, before anything else. |
| `X-Apple-AppAttest-KeyId` | The attested key ID, used together with the RevenueCat ID for rate-limit keying (step 3). |
| `X-RevenueCat-AppUserId` | Entitlement tier lookup only — this gateway reads tier, it does not own entitlement truth (file 16 does). |

Samples: [`samples/request-interpret.json`](samples/request-interpret.json),
[`samples/request-followup.json`](samples/request-followup.json)

## Model-tier routing (§9.3)

| `requestType` | Tier |
|---|---|
| `dailyCard` | small |
| `journalTagging` / `safetyPreScreen` | small |
| `oneCardContextual` / `threeCardContextual` | mid |
| `followupConversation` | mid |
| `monthlyReflection` (V1.2) | large |

Traditional card meanings never reach this gateway at all — authored content served by
file 09, zero AI cost.

Prompt structure to the model provider: `system` + `cardReference` concatenated first, in
that fixed order, ahead of every other layer — this is the stable shared prefix file 08
already guarantees is byte-identical across requests, so the provider's prefix caching
(if supported) actually pays off. Don't reorder layers per-request even when a layer is
absent.

## SSE event types

```
event: token
data: {"text": "The Fool suggests "}

event: token
data: {"text": "a season of "}

event: done
data: {"finishReason": "complete", "modelTier": "mid"}
```

| Event | When | Terminal? |
|---|---|---|
| `token` | Normal generation, one or more per response | No |
| `done` | Stream completed normally | Yes |
| `safety_suppressed` | Input classifier (file 11) flagged before any model call — no tokens ever sent, support response substituted. Fires regardless of remaining allowance, even for a free user at zero. | Yes, no prior `token` events |
| `paywall` | Free tier exhausted (3 lifetime / 1-per-week) — no model call made. Client renders this as the named-limit paywall trigger, not a generic error. | Yes, no prior `token` events |
| `error` | Transient failure after streaming may have already started (provider timeout, etc.) | Yes |

Notes:
- Premium soft-ceiling downgrade is **invisible** on the wire — the request just proceeds
  normally through `token`/`done` on the small model tier instead of mid/large. `done.modelTier`
  reflects the actual tier used, but nothing in the stream flags it as a "downgrade" —
  the client never renders degradation messaging (step 3).
- Output-side safety screening (the other half of file 11's two checkpoints) screens
  generated text before each `token` event is emitted, not after the full response — if it
  trips mid-stream, the correct behavior is to stop emitting `token` events and send
  `safety_suppressed` as the terminal event instead of `done`, even though some tokens may
  already have reached the client. (The brief doesn't fully specify mid-stream
  suppression semantics beyond "screening generated text before it streams" — treat
  already-sent tokens as unretractable and this as the closest honest terminal state.)
- Hard timeout at 20s: if `done`/terminal event hasn't fired by then, close the stream;
  whatever `token` events already arrived are what the client keeps (§6.7 partial-state
  handling) — no distinct SSE event needed for this, it's just a connection close.

Samples:
[`samples/sse-success.txt`](samples/sse-success.txt),
[`samples/sse-safety-suppressed.txt`](samples/sse-safety-suppressed.txt),
[`samples/sse-paywall-free-exhausted.txt`](samples/sse-paywall-free-exhausted.txt)

## Rate limit tiers (§9.4, step 3)

| Tier | Limit | At limit |
|---|---|---|
| Free | 3 interpretations lifetime, then 1/week | `paywall` SSE event, no model call |
| Premium | 40 interpretations + 200 follow-ups/month (soft) | Silently downgrade to small model, respond normally via `token`/`done` |
| Abuse | 3× premium ceiling/month | Flag for manual review, hard rate-limit further requests (plain `429`, not SSE) |

Keyed on **App Attest key ID + RevenueCat app user ID together** (step 3) — neither alone
is sufficient (device multiplication vs. account sharing across attest keys).

## Zero-retention logging

Every completed request logs **only**:

```json
{
  "timestamp": "2026-08-08T14:03:21Z",
  "appAttestKeyId": "b64-key-id",
  "revenueCatAppUserId": "rc_abc123",
  "requestType": "oneCardContextual",
  "modelTier": "mid",
  "inputTokens": 1840,
  "outputTokens": 410,
  "latencyMs": 3120,
  "costUsd": 0.0142,
  "outcome": "complete"
}
```

Never prompt/response content, never anything joinable back to a specific reading or
journal entry. `outcome` ∈ `complete` / `safety_suppressed` / `paywall` / `error` /
`timeout`.

Sample: [`samples/log-entry-example.json`](samples/log-entry-example.json)

## Errors (pre-stream only — see Transport model above)

Samples:
[`samples/error-app-attest-rejected.json`](samples/error-app-attest-rejected.json) (401),
[`samples/error-abuse-hard-limit.json`](samples/error-abuse-hard-limit.json) (429)

## Cost targets to validate against (§13.4 — not enforced by the contract itself)

Blended cost ceiling ≈ $0.0175/call (validate against real provider pricing, don't
hard-code). COGS target ≤12% of net revenue (≤$0.56/subscriber/mo) at ~32 calls/mo median
usage. Payload budget 1,500–3,000 input tokens. None of this is a wire-format concern, but
the `costUsd`/`inputTokens` log fields above exist specifically to let it be monitored.

## Things NOT covered here (see the implementation brief)

- Actual App Attest verification logic, safety classifier internals (file 11), model
  provider selection/failover, DPA/zero-retention contractual sign-off with the provider
  (step 10 — legal, not wire format), operational dashboards.
