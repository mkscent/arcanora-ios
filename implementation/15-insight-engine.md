# Insight and pattern engine

## PRD references
§10 Insight and pattern engine (all subsections). `docs/PRD-reference.md` lines
~813–861.

## Goal
Build the on-device statistical engine that produces real, defensible pattern signal
from a fair 78-card deck — replacing the statistically unsound v1.0 concept ("The Hermit
appeared 5 times," a ~1-in-200,000 event misrepresented as a pattern). **The surfaced
feature ships V1.2, but the data-capture requirements start on P0 day one** — a user who
joins at launch should have twelve months of usable pattern data by the time this
feature arrives. Do not defer the data-capture pieces of this file alongside the UI.

## Prerequisites
Files 01 (data model), 03 (draw engine — supplies the fair-random draws this engine's
math depends on), 13 (journal — supplies mood/theme signal).

## Scope
In scope (data capture, P0): ensuring every `Reading`/`ReadingCard`/`JournalEntry`
carries the fields this engine will need later (mood, category/topic, timestamps,
sequence numbers — should already exist from files 01/03/13, this file's job is to audit
that nothing needed is missing). In scope (computation engine, V1.2 but buildable now):
all 8 signal sources, the on-device statistics engine itself, threshold gating, journal
theme extraction.
Out of scope: any UI surface for insights beyond file 06's honest progress-count stub
(V1.2 UI is a separate, later effort not covered by this file — this file is the engine
and its data contract, not the presentation layer).

## Data model touched
Reads `Reading`, `ReadingCard`, `JournalEntry`, `Mood`. Writes `Insight`, `InsightRun`
(records what was computed, when, against what sample — for later audit/explainability).

## Implementation steps
1. **Data-capture audit (do this first, P0-critical)**: confirm every field this engine's
   signal sources need is already being captured by files 01/03/13 — reading timestamps,
   sequence numbers, topic/category, mood, orientation, and whether a reading was a
   genuine random draw vs. a seeded one (file 14's "Read with this card" must be
   excludable). If anything is missing, this is a blocking gap to raise, not something to
   silently work around later — retrofitting lost data after launch loses that cohort's
   history permanently per §10, and is called out as a named risk in §19.
2. Build `Arcanora/Engine/InsightEngine.swift` implementing each signal source from
   §10.1's table, each as an independent, testable pure function over local data:
   - **Suit distribution**: 14/78 cards per suit ≈ 18% base rate; minimum 30 cards drawn.
   - **Major vs Minor Arcana**: base rate 28.2%; minimum 30 cards drawn.
   - **Topic × card correlation**: user's own distribution across categories; minimum
     20 readings across ≥2 categories.
   - **Mood × card correlation**: uses recorded mood; minimum 15 readings with mood.
   - **Journal themes**: recurring topics from the user's own writing; minimum 10 journal
     entries. See step 4 for the extraction approach.
   - **Reversal rate**: base rate 50%; minimum 30 cards drawn.
   - **Repeated card**: valid only at ≥3 occurrences within the last 30 drawn cards
     (p≈0.007); minimum 30 cards drawn.
   - **Practice rhythm**: when/how often/at what intervals; minimum 10 readings.
   All computation runs entirely on device in Swift — no server call, no server
   involvement possible (the backend has no access to this data per §16).
3. Implement threshold gating exactly per §10.3:
   - No insight surfaces before **10 completed readings** total — before that, Insights
     shows honest progress only, never a fabricated observation (matches file 06's stub).
   - Card-derived insights: surface only at ≥1.5 standard deviations from expected
     distribution, with the minimum sample from the table above.
   - Journal/mood-derived insights: surface at a frequency threshold instead — a theme
     appearing in ≥30% of entries over ≥10 entries.
   - Show **one insight per surface** — the strongest current insight, never a wall of
     statistics.
   - Every insight states its evidence with a number ("You've drawn Cups in 34% of your
     readings — well above the usual 18%") — a claim without its number is explicitly
     called out as unacceptable ("a claim without its number is a horoscope").
   - If nothing clears threshold, the honest state is "Nothing stands out this month —
     which is its own kind of answer" — build this as a first-class return value from the
     engine (`InsightResult.nothingStandsOut`), not an error/empty state hacked in at the
     UI layer.
   - Insights are strictly descriptive, never predictive — audit generated copy templates
     for any forward-looking language and reject it in code review.
4. Implement journal theme extraction as the one signal source needing language
   understanding, per [DECISION D-10]: build the **on-device** path first (NaturalLanguage
   framework keyword/entity extraction — free, private, cruder), and structure the
   engine so an AI-gateway-based path (better quality, requires §17.1 consent) is a
   pluggable alternative, not a rewrite, if the on-device approach proves insufficient.
   Recommendation is on-device for V1.2 launch — "your journal never leaves your phone"
   is treated as a stronger claim than marginally better theme detection; do not default
   to the AI path.
5. Persist every computation as an `InsightRun` record (what was computed, when, against
   what sample size) so any surfaced insight can be explained/audited after the fact —
   this is a stated structural requirement in §11.2, not optional bookkeeping.
6. Build the monthly reflection data pipeline (V1.2, §10.4) as a distinct function:
   generated for users with ≥8 readings in the prior month, computing reading count,
   cards drawn, suit distribution vs. baseline, dominant topic, mood arc, and recurring
   journal themes **entirely on device**, then sending only the resulting aggregate
   numbers (counts/percentages/deviations) — never raw journal text — to the AI gateway
   (file 10) for the written 200–300 word essay. Enforce this data-minimization boundary
   in code, not just documentation: the function that calls the gateway should have no
   code path that can access raw `JournalEntry.note` text.
7. Write a statistics test suite validating the actual math: simulate large numbers of
   fair random draws and confirm the engine does NOT fire false-positive insights above
   the stated thresholds' expected false-positive rate — this is the file that failed
   silently in v1.0, so this test suite is the highest-value part of this whole file.

## Key specs to honor
Minimum samples: 30 cards drawn (suit/arcana/reversal/repeated-card), 20 readings across
≥2 categories (topic×card), 15 readings with mood (mood×card), 10 journal entries
(themes), 10 readings (practice rhythm). No insight before 10 total completed readings.
Card-derived threshold: ≥1.5 SD from expected. Journal/mood threshold: ≥30% of entries
over ≥10 entries. One insight per surface. Every insight states its evidence number.
Monthly reflection (V1.2): ≥8 readings in prior month, aggregate-only data sent to the
AI gateway, raw journal text never sent.

## Acceptance criteria
Derived from §10.3's rules directly (§21 doesn't cover this section since it's V1.2, but
the PRD's own rules are written as testable conditions):
- Given fewer than 10 completed readings, when the Insights surface is queried, then it
  returns an honest progress state, never a computed insight.
- Given a simulated fair-random draw history of any size, when run through the engine
  thousands of times in a test, then the false-positive insight rate stays consistent
  with the stated statistical thresholds (this is the core regression test against the
  v1.0 failure mode).
- Given no signal clears any threshold in a given period, when Insights is queried, then
  it returns the "Nothing stands out" state, never a fabricated pattern.
- Given a "Read with this card" seeded reading (file 14) exists in history, when suit/
  arcana/repeated-card statistics are computed, then that reading is excluded from the
  sample.
- Given the monthly reflection pipeline runs, when the AI gateway call is inspected, then
  the payload contains only aggregate numbers — no raw journal text is present in any
  network call this pipeline makes.

## Open decisions
[DECISION D-10] Journal theme extraction: on-device (recommended, built first per step 4)
vs. AI gateway. Needed by week 12 — blocks V1.2 insights ship date if unresolved. This
file is built for the on-device recommendation as the shipped default.
