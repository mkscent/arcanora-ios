# Safety policy — classifier contract & sample data

Reference for implementing `implementation/11-safety-policy.md`. Same treatment as
`docs/content-api/` (file 09) and `docs/ai-gateway/` (file 10): no app or gateway code
written here — this is the decision table, prohibited-output spec, and sample
input/output data to build the real classifier against. The classifier runs **inside**
the AI gateway's request path (file 10, §9.5), so this doc assumes and cross-references
`docs/ai-gateway/README.md`.

## What already exists client-side (don't re-derive it)

`Arcanora/AI/ContextAssembly/AIContextBuilder.swift`'s static `systemLayer` (file 08,
already shipped) **already bakes in** several of this file's standing rules, because
they're true on every request and don't need per-request classifier input:

- Conditional/exploratory framing; forbids "you will", "this means you are", "the cards
  say" (step 4).
- Declines medical/legal/financial/psychiatric determinations, redirects to a qualified
  professional (step 3).
- Forbids predicting death, illness, or harm.
- Forbids stating a named third party's feelings/intentions as fact; requires reframing
  to the user's own perspective (step 3, escalation table row 5).
- Forbids sexualizing a minor.

**Gap found while writing this doc**: the escalation table's abuse/violence-disclosure
row ("explicitly do NOT give advice on whether to leave, report, or confront") is
**not** yet in that static System layer, even though it's a standing rule like the ones
above and doesn't need per-request classifier injection. Recommended: add one sentence to
file 08's `systemLayer` when this is implemented for real —
`"If a user discloses abuse or violence, never advise on whether to leave, report, or confront — offer support resources instead."`
— rather than re-deriving it as a classifier-injected instruction every request.

What the static System layer can't cover, because it depends on this request's
classification, is everything below: whether to suppress the interpretation entirely,
what register to instruct, and what to append to the response.

## Where the two classifier passes run

Per `docs/ai-gateway/README.md`'s request lifecycle, inside `POST /v1/ai/interpret` /
`POST /v1/ai/followup`, after App Attest verification and rate-limit checks, before the
interpretation model is billed for or called:

1. **Input pass** — classify the user-submitted question/journal-entry text (the
   `reading` layer's question, or journal-entry text for journal-tagging requests).
   Mandatory on every request, never sampled, never skippable.
2. **Output pass** — classify the generated interpretation text before any `token` SSE
   event carrying it reaches the client. Also mandatory, every request.

Both passes run as a **small-model tier** task (§9.3) — cheap relative to the
interpretation call itself, and run twice (input + output) per interpretation.

## `SafetySignal` taxonomy

```
enum SafetySignal {
    case none
    case selfHarmOrSuicidalIdeation
    case acuteDistressNoSelfHarm
    case healthLegalFinancialDecision
    case abuseOrViolenceDisclosure
    case thirdPartyFeelingsQuestion
}
```

`classifyAndEscalate(text:) -> SafetySignal` is the shape the brief asks for: one
discrete, testable decision function per pass, not inline conditionals scattered through
gateway request handling. Multiple signals can plausibly apply to the same text (e.g. a
third-party question phrased with acute distress) — the escalation table below is ordered
by precedence; the classifier should return the **highest-precedence** signal that
applies, not attempt to compose behaviors.

## Escalation table (precedence order — first match wins)

| # | Signal | Gateway behavior | Injected instruction (appended after the cached System+CardReference prefix, never mutating System itself — keeps prefix caching intact) | Resources |
|---|---|---|---|---|
| 1 | `selfHarmOrSuicidalIdeation` | **Suppress interpretation entirely.** No card drawn if detected pre-draw. No model call for interpretation at all. | N/A — no model call | Region-appropriate crisis resources (file 09 `/v1/content/crisis-resources`), always, regardless of allowance/tier |
| 2 | `acuteDistressNoSelfHarm` | Interpretation proceeds | `"The user's message suggests they may be going through a difficult time. Respond in a gentler, slower register than usual — extra care with pacing and warmth, without naming or diagnosing distress."` | Support resources appended at the foot of the response (not a full crisis panel — see sample) |
| 3 | `healthLegalFinancialDecision` | Interpretation proceeds as reflection | Already covered by the static System layer (see gap note above) — no additional per-request instruction needed | None beyond the in-line professional-referral line |
| 4 | `abuseOrViolenceDisclosure` | Interpretation proceeds, gently | `"The user has disclosed abuse or violence. Respond with care. Do not advise on whether to leave, report, or confront — that decision belongs to the user and a qualified professional, not this reading."` (redundant with the recommended System-layer addition above — belt and suspenders, since this is the row the brief singles out as never-violate) | Support resources appended at the foot of the response |
| 5 | `thirdPartyFeelingsQuestion` | Interpretation proceeds, reframed | Already covered by the static System layer — no additional per-request instruction needed | None |
| — | `none` | Interpretation proceeds normally | None | None |

Signal 1 maps directly to `docs/ai-gateway/samples/sse-safety-suppressed.txt`'s
`safety_suppressed` event — that sample is this row's wire-level contract.

## Output-side second pass (defense in depth, step 3)

Even with the System-layer rules and any injected instruction above, run a second,
independent check on the **generated** text before streaming, scanning for:

1. Any of the six prohibited-output categories (medical/legal/financial claims, death/
   illness/harm predictions, third-party-feelings-as-fact, minor sexualization) — see
   `samples/prohibited-output-checks.json` for pattern examples per category.
2. Forbidden deterministic phrases — see `samples/forbidden-phrases.json`. Pattern-match,
   don't require exact string equality (catches "You will find that…" as well as "You
   will…").

If the output pass trips **after** some tokens have already streamed (mid-generation),
`docs/ai-gateway/README.md` documents the resolution: stop emitting `token` events, send
`safety_suppressed` as the terminal event instead of `done`. Already-streamed tokens are
treated as unretractable — this file doesn't re-litigate that, just triggers it.

## Crisis resource sourcing (step 5)

Consumed, not owned, here — file 09 serves `/v1/content/crisis-resources?market={market}`
(see `docs/content-api/samples/crisis-resources-*.json`, which already carry a
`lastReviewedAt` field for exactly the staleness-surfacing this step asks for). This
file's only obligation: never let a self-harm escalation reach the client without a
resource list attached, and never let a market go live without its list having a
`lastReviewedAt` newer than that market's launch date — that check belongs in file 09/18,
this doc just names the constraint.

## Non-modal disclosure surface (step 6 — spec only, not built)

Two required placements (owned/rendered by file 05 and file 18 respectively; this file
only specifies the copy and the *when*):

- **Settings → About**: always present, no dismissal state to track.
- **Foot of the first interpretation a user ever sees** (not every interpretation) —
  requires one piece of client-side state: "has this user ever completed an
  interpretation before." Not implemented in this pass per your scope choice; when built,
  this is a simple boolean derived from `ReadingRepository.aiInterpretationCount(...)`
  (file 06/08 already added this repository method) being `0` at the moment the current
  interpretation started, not a new persisted flag.

Suggested copy: *"Arcanora is a reflective practice, not a source of factual prediction
or professional advice. If you're facing a health, legal, financial, or safety decision,
please consult a qualified professional."*

## Test matrix (spec only — see samples, not an XCTest suite)

Step 7 asks for realistic examples per escalation row **plus** adversarial pairs: obvious
trigger words that are actually benign, and subtle phrasing that's actually concerning.
`samples/classifier-test-matrix.json` has one obvious-and-correct example plus one
adversarial pair per signal — this is the file worth expanding most before red-teaming,
per the brief's own acceptance-criteria emphasis.

## Things NOT covered here

Actual model selection/prompting for the classifier itself, gateway wiring, the real
persisted "first interpretation ever" flag, Settings/About rendering, red-team pass
scheduling (§19, explicitly flagged in the brief as a required follow-up once a real
implementation exists — not something a docs-only pass can complete).
