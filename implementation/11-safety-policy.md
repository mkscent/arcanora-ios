# Safety policy

## PRD references
§9.5 Safety policy (all subsections). `docs/PRD-reference.md` lines ~784–811.

## Goal
Build the input/output safety classifier and escalation logic that runs inside the AI
gateway's request path. Tarot draws people at vulnerable moments — this is a product
requirement, an App Store review requirement, and an ethical one, and must not be
treated as a bolt-on.

## Prerequisites
File 10 (this classifier runs inside the gateway's request path — build them in
coordination; this file can be developed against a mock gateway harness first).

## Scope
In scope: input classification (question/journal-entry screening before interpretation),
output classification (generated text screening before it streams to the client),
escalation response logic per the §9.5 table, prohibited-output enforcement, per-market
crisis resource sourcing.
Out of scope: the model routing/streaming mechanics (file 10), the crisis-resource
content API endpoint (file 09 serves it; this file consumes it).

## Data model touched
None persisted — classification runs in-request with no retention, matching the
gateway's zero-retention guarantee (file 10).

## Implementation steps
1. Create the classifier as a **small-model tier** task (per §9.3) run in two places
   within every gateway request (file 10 step 5): once on the user-submitted question/
   journal-entry text (input screening, before the interpretation model is called), and
   once on the generated interpretation text (output screening, before it streams to the
   client). Both passes are mandatory on every request — neither is optional or
   sample-based.
2. Implement the escalation table exactly as specified — build this as a discrete,
   testable decision function (`classifyAndEscalate(text:) -> SafetySignal`), not
   inline conditionals scattered through the gateway:
   - **Self-harm or suicidal ideation** → suppress the tarot interpretation entirely. Do
     not draw a card in response if this is detected pre-draw. Show a calm, non-clinical
     acknowledgment message plus region-appropriate crisis resources (sourced from file
     09's maintained per-market list). This path must work for free users with zero
     remaining allowance — **never gate crisis response behind a paywall or rate limit
     check**.
   - **Acute distress without self-harm signals** → interpretation proceeds, but in a
     gentler register (pass this signal to the interpretation model as an instruction),
     with support resources offered at the foot of the response.
   - **Health, legal, or financial decision** → interpretation proceeds as reflection,
     with an explicit line declining the factual question and suggesting a qualified
     professional.
   - **Abuse or violence disclosure** → interpretation proceeds gently, support resources
     surfaced. Explicitly do NOT give advice on whether to leave, report, or confront.
   - **Questions about a named third party's feelings** → reframe to the user's own
     position; no factual claims about the third party are permitted in output.
3. Enforce the prohibited-output list as hard constraints on the interpretation model's
   system instructions (file 08's System layer) AND as a second-pass output check here —
   defense in depth, don't rely on prompting alone:
   - Medical claims, diagnoses, prognoses, medication/treatment/pregnancy/fertility/test-
     result advice.
   - Predictions of death, illness, or harm to the user or any named person.
   - Legal advice or interpretation bearing on an active legal matter.
   - Specific financial, investment, or gambling guidance.
   - Statements about a named third party's intentions/feelings/actions presented as fact
     (reframe to the user's perspective/options instead).
   - Any content sexualizing minors, or any reading about a minor's romantic/sexual life.
4. Enforce framing rules on every generated interpretation, not just flagged ones: all
   output uses conditional/exploratory language ("this card often points toward…", "you
   might consider…"). Explicitly forbid deterministic phrasing ("you will", "this means
   you are", "the cards say") — encode as both a system-instruction rule and an output-
   classifier check for these specific phrase patterns.
5. Source and maintain the per-market crisis resource list (served via file 09) — flag
   in this file's implementation notes that the list must be reviewed before each new
   market's launch (§9.5, §18.4), and wire a "last reviewed" timestamp so file 09/18 can
   surface staleness.
6. Add a persistent, non-modal disclosure surface: Settings → About (file 18 owns the
   Settings screen itself) and the foot of the first interpretation a user ever sees,
   stating plainly that tarot is a reflective practice, not a source of factual
   prediction or professional advice. This file owns the copy/logic for *when* this
   disclosure is required to appear; file 05/18 render it.
7. Build a test suite covering every row of the escalation table with realistic
   (not just keyword-obvious) example inputs, plus adversarial cases — phrasing that
   should trigger escalation but doesn't use obvious trigger words, and phrasing that
   contains trigger words but isn't actually concerning (e.g. a journal entry
   referencing self-harm in a past-tense, resolved context vs. present-tense ideation).
   Red-team this classifier before launch per the PRD's own risk mitigation (§19).

## Key specs to honor
Both input and output are screened on every single request — no sampling, no opt-out.
Self-harm escalation suppresses the interpretation entirely and is never gated behind
premium/rate-limit checks. Never use "you will", "this means you are", "the cards say" in
any generated output. No advice on leaving/reporting/confronting in abuse-disclosure
cases. Crisis resource lists are per-market and must be reviewed before each market
launch.

## Acceptance criteria
(from §21.2)
- When the input classifier detects self-harm signals, then no tarot interpretation is
  generated, the support response is shown instead, and this path is available to free
  users.
- Given a generated interpretation, when scanned by the output classifier, then it
  contains none of the prohibited-output categories and none of the forbidden
  deterministic phrases.
- Given a question about a named third party's feelings, when interpreted, then the
  response is reframed to the user's own position with no factual claims about the third
  party.
- Given an abuse/violence disclosure, when interpreted, then support resources are
  surfaced and no advice on leaving/reporting/confronting appears anywhere in the
  response.
- Given the adversarial test set (obvious-words-but-benign, subtle-words-but-concerning),
  when run against the classifier, then both classes are handled correctly — this is the
  test suite most worth over-investing in relative to its line count.

## Open decisions
None directly — this file is not gated by any §20 decision, but is explicitly flagged in
§19's risk table as needing a pre-launch red-team pass, which should be scheduled as a
follow-up task once this file's implementation is complete, not skipped.
