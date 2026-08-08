# AI conversation sheet

## PRD references
§7.5 AI conversation, §9.1 What the AI does and does not do (clarification-card
boundary). `docs/PRD-reference.md` lines ~621–627, ~706–710.

## Goal
Build the "Ask a follow-up" conversation surface as a detented bottom sheet over the
reading — explicitly not a standalone chat screen, and explicitly not styled like a
messaging app.

## Prerequisites
Files 05 (reading flow — this sheet opens from its Actions step), 10 (AI gateway — for
follow-up turns), 11 (safety policy — applies to every turn, not just the initial
interpretation).

## Scope
In scope: sheet presentation/detents, message rendering (non-chat-bubble style),
suggested follow-up chips, clarification-card flow, conversation persistence, reading
immutability enforcement.
Out of scope: the gateway/streaming mechanics themselves (file 10), journal integration
beyond persisting the transcript alongside the reading (file 13 reads it for entry
detail).

## Data model touched
Creates `AIConversation`, `AIMessage` records linked to the `Reading`. Reads `Reading`/
`ReadingCard` (must remain untouched — see step 5). If a clarification card is drawn,
creates a new `ReadingCard` flagged `isClarification: true` linked to the same `Reading`.

## Implementation steps
1. Create `Arcanora/Features/AIConversation/AIConversationSheet.swift` presented as an
   `AppSheet` (file 00) opening at **medium detent** by default, with the reading staying
   visible in the top third of the screen at all times — this sheet is a conversation
   *about* a reading, and the reading must never scroll fully out of view. Support drag-
   to-large-detent for longer exchanges.
2. Style explicitly as continuous prose, not messaging: no avatars, no bubble tails, no
   typing-dots indicator. User turns render right-aligned, sans-serif, at 90% width. AI
   turns render full-width serif, visually continuous with the interpretation block
   above (reuse `InterpretationBlockShell` from file 00 for AI turns, not a new bubble
   component).
3. After the first interpretation, render up to 3 suggested follow-up chips, generated
   from the actual cards drawn in this reading (not generic prompts) — call file 10's
   gateway for these at interpretation-completion time, or have file 10 return them
   alongside the initial interpretation response to avoid an extra round trip. This is
   flagged in the PRD as the primary discovery mechanism for the whole feature — don't
   treat it as a minor detail.
4. Implement the clarification-card flow: the AI never draws a card unprompted. If the
   user types a request for one, or taps a suggested "Draw a clarifying card" chip, draw
   through file 03's `DrawEngine` (same engine, no special-cased randomness), render it
   with file 04's **full** reveal animation inside the sheet (not an abbreviated version),
   and persist it as a `ReadingCard` permanently flagged `isClarification: true` in the
   reading record — this flag must be visible wherever the reading is later displayed
   (file 13's journal entry detail).
5. Enforce reading immutability from this surface: no code path in this file may alter
   the original `Reading`'s cards, positions, orientations, or initial interpretation
   text. Write a test that runs a full conversation (including a clarification draw) and
   asserts the original reading's core fields are byte-identical before and after.
6. Persist the conversation transcript (`AIConversation`/`AIMessage`) alongside the
   `Reading` — it must be visible whenever that reading is reopened later (file 13's
   entry detail view renders it inline, per file 13's own spec).
7. Route every user turn (and generated response) through file 11's safety classifier —
   this is not a one-time check at first interpretation; every follow-up message is
   independently screened, since a conversation can drift into different territory than
   the original question.
8. Handle offline/rate-limit states consistent with file 05/10: if the user is offline or
   has exhausted their follow-up allowance (§9.4 — free tier gets follow-ups during the
   first reading only; premium gets 200/month soft ceiling), disable the input with the
   reason stated, never hide it silently.
9. Enforce at most one modal at a time (§6.12 anti-pattern) — if this sheet is open,
   nothing else (paywall, another sheet) may present concurrently; queue or dismiss as
   needed rather than stacking.

## Key specs to honor
Opens at medium detent, reading visible in top third always. No chat-bubble styling
anywhere. Up to 3 follow-up chips generated from the actual drawn cards. Clarification
cards use the full reveal animation and are permanently labelled in the record. Original
reading is immutable — no exceptions for any conversation-triggered action. Free tier:
follow-ups only during the first reading; premium: 200/month soft ceiling (§9.4).

## Acceptance criteria
(from §21.2)
- Given a completed reading, when the user opens the follow-up sheet, then the drawn
  cards remain visible above the conversation at the medium detent.
- When the user asks a follow-up, then the response references only the cards already
  drawn and never introduces a new card unprompted.
- When the user requests a clarification card, then it is drawn through the draw engine,
  revealed with the full animation, and permanently labelled "Clarification" in the
  reading record.
- When any AI turn completes, then the original reading's cards, positions, orientations,
  and initial interpretation are byte-identical to before the turn.
- Given the sheet is open, when any other modal-triggering action occurs elsewhere in the
  app, then no second modal is presented concurrently.

## Open decisions
None directly — depends on files 10/11 being complete, but has no independent §20
dependency.
