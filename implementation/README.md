# Arcanora implementation plan

This directory breaks the Arcanora PRD (`../docs/PRD-reference.md`) into 21 standalone
implementation briefs. Each file is written so you can open **just that file** in a fresh
Claude Code session — plus the PRD reference for section lookups — and execute it end to
end without reloading the whole PRD or this README.

## How to use this

1. Work through files in numeric order (00 → 20). Each file states its prerequisites;
   don't skip ahead unless you've genuinely already satisfied them.
2. Hand the file to Claude Code as the task brief, e.g.:
   `Implement implementation/03-draw-engine.md. Reference docs/PRD-reference.md for exact
   section text if a step is ambiguous.`
3. Before moving to the next file, walk the **Acceptance criteria** section and confirm
   each one — treat it as a checklist, not prose.
4. Anything flagged `[DECISION D-n]` or `[ASSUMPTION]` in a file is still open per PRD §20.
   Resolve it (or explicitly accept the PRD's recommendation) before building on top of it.

## Phase 0 — Foundation

| File | Depends on |
|---|---|
| [00-project-foundation-and-design-tokens.md](00-project-foundation-and-design-tokens.md) | Nothing — first file to run |
| [01-data-model-and-cloudkit.md](01-data-model-and-cloudkit.md) | 00 (project must exist) |
| [02-card-content-pipeline.md](02-card-content-pipeline.md) | 01 (CardMeaning entity must exist) |

## Phase 1 — Core loop

| File | Depends on |
|---|---|
| [03-draw-engine.md](03-draw-engine.md) | 01, 02 (Reading/ReadingCard entities + spread content) |
| [04-motion-and-haptics-system.md](04-motion-and-haptics-system.md) | 00 (design tokens) |
| [05-reading-flow.md](05-reading-flow.md) | 03, 04 (draw engine + reveal components) |
| [06-home-screen.md](06-home-screen.md) | 05 (reading flow it launches into) |
| [07-onboarding.md](07-onboarding.md) | 05, 06 (first reading happens inside onboarding) |

## Phase 2 — AI layer

| File | Depends on |
|---|---|
| [08-ai-context-assembly-client.md](08-ai-context-assembly-client.md) | 01 (reads Reading/Journal history) |
| [09-backend-content-api.md](09-backend-content-api.md) | 02 (serves the same content model) |
| [10-backend-ai-gateway.md](10-backend-ai-gateway.md) | 08 (consumes the context payload it builds) |
| [11-safety-policy.md](11-safety-policy.md) | 10 (runs inside the gateway request path) |
| [12-ai-conversation-sheet.md](12-ai-conversation-sheet.md) | 05, 10, 11 (needs a reading + a working gateway) |

## Phase 3 — Compounding layer

| File | Depends on |
|---|---|
| [13-journal.md](13-journal.md) | 01, 05 (readings must be saveable first) |
| [14-encyclopedia.md](14-encyclopedia.md) | 02 (card content pipeline) |
| [15-insight-engine.md](15-insight-engine.md) | 01, 03, 13 (needs readings + journal data flowing from P0 day one, even though the surfaced feature ships V1.2) |

## Phase 4 — Business & platform

| File | Depends on |
|---|---|
| [16-subscription-and-paywall.md](16-subscription-and-paywall.md) | 06, 07 (paywall trigger moments live in Home/onboarding flows) |
| [17-notifications.md](17-notifications.md) | 06, 07 (permission is requested after first reading) |
| [18-privacy-and-security-controls.md](18-privacy-and-security-controls.md) | 01, 08, 13 (governs data it doesn't create) |
| [19-states-and-accessibility.md](19-states-and-accessibility.md) | Cross-cutting — run after 05–17 exist, as a pass over all of them |
| [20-widgets-and-sharing.md](20-widgets-and-sharing.md) | 03, 06 (draw engine + Home's completed-state visuals) |

## Notes

- This plan is P0-scoped unless a file says otherwise (several — 15, 19's some items, 20 —
  are explicitly V1.1/V1.2 per PRD §18.2, but are included here because their data
  requirements start on day one).
- Ten decisions in PRD §20 (D-1…D-10) are unresolved as of the PRD's writing. Files that
  depend on one carry an `## Open decisions` section — check it before starting that file.
