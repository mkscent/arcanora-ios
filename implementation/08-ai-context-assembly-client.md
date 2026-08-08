# AI context assembly (client)

## PRD references
§9.2 Context assembly, §9.1 What the AI does and does not do. `docs/PRD-reference.md`
lines ~706–741.

## Goal
Build the on-device logic that selects relevant history/journal context and assembles
the payload sent to the stateless AI gateway. Because the backend has no access to user
data (§16), all retrieval and payload assembly happens on the client — this is one of
the more architecturally unusual pieces of the app and deserves care.

## Prerequisites
File 01 (Reading/JournalEntry repositories to query against).

## Scope
In scope: the 5-layer payload structure, history/journal gating logic, client-side
relevance retrieval (keyword/structured matching), consent-aware omission, payload size
budgeting.
Out of scope: the actual network call / streaming / model routing (file 10 — this file
produces the payload, file 10's gateway consumes it), the safety classifier (file 11 —
runs server-side on this payload's content).

## Data model touched
Reads `Reading`, `ReadingCard`, `JournalEntry`, `Preferences` (experience level, reading
style, interests), `CardMeaning` (authored keywords/core meanings). Writes nothing.

## Implementation steps
1. Create `Arcanora/AI/ContextAssembly/AIContextBuilder.swift`. Build the payload as 5
   ordered layers, in this exact order (order matters for prompt-prefix caching — see
   step 5):
   - **System**: role, tarot-first framing, safety policy, output structure, register
     rules. Static content, always included.
   - **Reading**: cards, positions, orientations, spread name, question, category. Always
     included.
   - **User profile**: experience level, reading style, interests — compact, budget
     **under 60 tokens**. Always included.
   - **Card reference**: authored keywords + core meanings for the drawn cards only (not
     the full 78-card set) — pulled from `CardMeaning` (file 02). Always included; this
     grounds the model in authored content rather than its own recall of tarot meanings.
   - **History**: up to 3 prior readings. Included only when gated (step 2).
   - **Journal**: up to 2 relevant journal excerpts. Included only when gated (step 2) AND
     consented (step 4).
2. Implement history gating exactly as specified — all three conditions must hold:
   (a) user has ≥5 prior readings, (b) retrieval returns a prior reading above a
   relevance threshold on card overlap or topic-category match, (c) the prior reading is
   within 90 days. If any condition fails, omit the History layer entirely — do not send
   a weaker/partial version.
3. When history is used, the payload must instruct the model to say so explicitly in the
   generated text (e.g. "You drew The Tower on a similar question three weeks ago") —
   encode this as an explicit instruction in the System layer, not left to model
   discretion. Invisible personalization is a product violation, not just a quality
   issue.
4. Implement client-side relevance retrieval in `Arcanora/AI/ContextAssembly/
   RelevanceRetriever.swift` using **keyword and structured matching only** for P0 — card
   overlap, topic category, tag match, recency. No embeddings, no CoreML model in P0 (see
   Open decisions — D-9). This runs entirely on device, synchronously fast enough not to
   delay the beat-2 AI request dispatch from file 05.
5. Structure the payload so the shared prefix — System layer + Card reference layer —
   leads every request, since these two layers are the only ones with enough cross-request
   stability to benefit from provider-side prefix caching. Do not reorder layers
   per-request even when a layer is empty (e.g. skip History cleanly, don't collapse the
   ordering).
6. Enforce the consent boundary: check the AI-personalization consent state (file 18 owns
   the actual consent UI/storage) before including History or Journal layers. If consent
   is declined, this builder must produce a valid payload using only System + Reading +
   User profile + Card reference — verify via a test that no `JournalEntry` or prior
   `Reading` content appears in the payload when consent is off, even if gating (step 2)
   would otherwise have included it.
7. Add payload size instrumentation: log/assert the assembled payload's estimated token
   count and confirm it falls within the 1,500–3,000 input-token budget stated in §13.4.
   Surface this as a debug-build warning if a payload exceeds ~3,000 tokens, since larger
   payloads directly increase AI COGS (§13.4) and this must be caught before it reaches
   production traffic.
8. Expose a single async function, `buildInterpretationPayload(for reading: Reading) async
   -> AIRequestPayload`, as the integration point files 05 and 10 call — keep the
   retrieval/gating logic fully encapsulated behind it.

## Key specs to honor
User profile layer: under 60 tokens. History layer: up to 3 prior readings, gated on
≥5 total prior readings + relevance threshold + within 90 days. Journal layer: up to 2
excerpts, gated the same way plus explicit consent. Payload budget: 1,500–3,000 input
tokens per interpretation (validate against real traffic in week 15 per §13.4 — flag this
as a post-launch validation task, not a one-time check). Shared prefix (System + Card
reference) must lead every payload for prefix-caching to apply.

## Acceptance criteria
(from §21.4, consent-relevant clause, plus derived criteria)
- When the user declines AI personalization consent, then no journal or history content
  leaves the device — interpretation continues using only the Reading and User profile
  layers.
- Given a user with fewer than 5 prior readings, when a payload is built, then the
  History layer is omitted entirely, not partially populated.
- Given history is included, when the payload is inspected, then the System layer
  contains an explicit instruction to surface the historical reference in generated text.
- Given a payload is assembled, when its estimated token count is measured, then it falls
  within 1,500–3,000 tokens for a typical reading (1–3 cards, ≤2 journal excerpts).
- Given the System and Card reference layers, when two payloads for the same drawn cards
  are compared, then those two layers are byte-identical regardless of the user's
  question or history — confirming prefix-cache eligibility.

## Open decisions
[DECISION D-9] On-device retrieval: keyword matching (P0, as built here) vs embeddings.
Needed by week 5. This file is built strictly for the keyword/structured-matching
recommendation; embeddings are an explicit V1.2 upgrade path if retrieval quality proves
insufficient, not something to partially build now.
