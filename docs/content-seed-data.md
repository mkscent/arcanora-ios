# Content seed data — for generating & populating the backend

Companion to `docs/api-reference.md` (which documents the wire format) — this file is the
actual data to populate it with. Two different situations live in this repo already, and
they need different treatment:

- **Deck, card catalog, and spreads are real, complete, and ready to use as-is.** All 78
  cards and all 7 spreads are already fully specified below — copy them directly into your
  backend, no generation needed.
- **Card meanings (78 × 11 prose fields) and reflection prompts (200) are currently
  placeholder text in this repo** (`Content/Bundled/v0/meanings/en/classic/*.json`,
  `Content/Bundled/v0/reflection-prompts/en.json` — every field literally starts with
  `[PLACEHOLDER]`, shipped that way deliberately so layout/Dynamic Type/scroll behavior
  had realistic-length text to render against before real copy existed). This file gives
  you the exact schema, the full list of what to generate, one fully-worked example to
  calibrate tone against, and the voice rules to follow.

## ⚠️ Before you ship generated content: read this

The PRD is explicit and this is a named decision, not a suggestion:

> Authorship: Written or substantively edited by a named tarot writer under contract.
> AI-drafted-then-edited is acceptable and expected for speed; **AI-generated-and-shipped
> is not.** [DECISION D-4]
>
> Why it matters: the "traditional" meanings being themselves generated undermines the
> app's own credibility principle. Experienced readers detect subtly wrong meanings
> immediately, and those reviews are disproportionately influential in this category.

Practical implication: generate a first draft however you like (this file is built for
exactly that), but route it through a real tarot-literate editor before it goes live. Treat
everything in "Section 2" below as a **draft-quality starting point**, not launch copy.

---

## Section 0: locale & versioning

Every file below is `locale: "en"`, `deckID: "classic"`. Bump the relevant `*Version`
string (any opaque value — a content hash, a date stamp, an incrementing counter) whenever
you change a bucket, per `docs/api-reference.md` §1.1. Suggested starting versions if
you're populating a fresh backend: `"1.0.0"` everywhere (matches what's already in this
repo's bundled `manifest.json`).

---

## Section 1: Deck — ready to use, no generation needed

```json
{
  "id": "classic",
  "name": "Smith-Waite Classic",
  "isDefault": true,
  "cardBackAssetName": "card-back-classic",
  "releaseVersion": "1.0.0"
}
```

---

## Section 2: Card catalog (structural, all 78) — ready to use, no generation needed

Schema (`CardPayload`):
```
slug          String   stable identifier, kebab-case, never changes once shipped
deckID        String   "classic"
name          String   display name
arcana        String   "major" | "minor"
suit          String?  null for major arcana; "wands" | "cups" | "swords" | "pentacles" for minor
number        Int      0-21 for major arcana (The Fool=0); 1-14 for minor (Ace=1 ... King=14)
sortOrder     Int      0-77, display/draw order — major arcana first, then wands/cups/swords/pentacles ace-to-king
imageAssetName String  asset catalog name for the card face artwork
```

Full 78-card list (slug, name, arcana, suit, number, sortOrder — `imageAssetName` follows
the pattern `card-{slug}` for every row, e.g. `card-the-fool`, `card-ace-of-wands`):

```json
[
  { "slug": "the-fool", "name": "The Fool", "arcana": "major", "suit": null, "number": 0, "sortOrder": 0 },
  { "slug": "the-magician", "name": "The Magician", "arcana": "major", "suit": null, "number": 1, "sortOrder": 1 },
  { "slug": "the-high-priestess", "name": "The High Priestess", "arcana": "major", "suit": null, "number": 2, "sortOrder": 2 },
  { "slug": "the-empress", "name": "The Empress", "arcana": "major", "suit": null, "number": 3, "sortOrder": 3 },
  { "slug": "the-emperor", "name": "The Emperor", "arcana": "major", "suit": null, "number": 4, "sortOrder": 4 },
  { "slug": "the-hierophant", "name": "The Hierophant", "arcana": "major", "suit": null, "number": 5, "sortOrder": 5 },
  { "slug": "the-lovers", "name": "The Lovers", "arcana": "major", "suit": null, "number": 6, "sortOrder": 6 },
  { "slug": "the-chariot", "name": "The Chariot", "arcana": "major", "suit": null, "number": 7, "sortOrder": 7 },
  { "slug": "strength", "name": "Strength", "arcana": "major", "suit": null, "number": 8, "sortOrder": 8 },
  { "slug": "the-hermit", "name": "The Hermit", "arcana": "major", "suit": null, "number": 9, "sortOrder": 9 },
  { "slug": "wheel-of-fortune", "name": "Wheel of Fortune", "arcana": "major", "suit": null, "number": 10, "sortOrder": 10 },
  { "slug": "justice", "name": "Justice", "arcana": "major", "suit": null, "number": 11, "sortOrder": 11 },
  { "slug": "the-hanged-man", "name": "The Hanged Man", "arcana": "major", "suit": null, "number": 12, "sortOrder": 12 },
  { "slug": "death", "name": "Death", "arcana": "major", "suit": null, "number": 13, "sortOrder": 13 },
  { "slug": "temperance", "name": "Temperance", "arcana": "major", "suit": null, "number": 14, "sortOrder": 14 },
  { "slug": "the-devil", "name": "The Devil", "arcana": "major", "suit": null, "number": 15, "sortOrder": 15 },
  { "slug": "the-tower", "name": "The Tower", "arcana": "major", "suit": null, "number": 16, "sortOrder": 16 },
  { "slug": "the-star", "name": "The Star", "arcana": "major", "suit": null, "number": 17, "sortOrder": 17 },
  { "slug": "the-moon", "name": "The Moon", "arcana": "major", "suit": null, "number": 18, "sortOrder": 18 },
  { "slug": "the-sun", "name": "The Sun", "arcana": "major", "suit": null, "number": 19, "sortOrder": 19 },
  { "slug": "judgement", "name": "Judgement", "arcana": "major", "suit": null, "number": 20, "sortOrder": 20 },
  { "slug": "the-world", "name": "The World", "arcana": "major", "suit": null, "number": 21, "sortOrder": 21 },

  { "slug": "ace-of-wands", "name": "Ace of Wands", "arcana": "minor", "suit": "wands", "number": 1, "sortOrder": 22 },
  { "slug": "two-of-wands", "name": "Two of Wands", "arcana": "minor", "suit": "wands", "number": 2, "sortOrder": 23 },
  { "slug": "three-of-wands", "name": "Three of Wands", "arcana": "minor", "suit": "wands", "number": 3, "sortOrder": 24 },
  { "slug": "four-of-wands", "name": "Four of Wands", "arcana": "minor", "suit": "wands", "number": 4, "sortOrder": 25 },
  { "slug": "five-of-wands", "name": "Five of Wands", "arcana": "minor", "suit": "wands", "number": 5, "sortOrder": 26 },
  { "slug": "six-of-wands", "name": "Six of Wands", "arcana": "minor", "suit": "wands", "number": 6, "sortOrder": 27 },
  { "slug": "seven-of-wands", "name": "Seven of Wands", "arcana": "minor", "suit": "wands", "number": 7, "sortOrder": 28 },
  { "slug": "eight-of-wands", "name": "Eight of Wands", "arcana": "minor", "suit": "wands", "number": 8, "sortOrder": 29 },
  { "slug": "nine-of-wands", "name": "Nine of Wands", "arcana": "minor", "suit": "wands", "number": 9, "sortOrder": 30 },
  { "slug": "ten-of-wands", "name": "Ten of Wands", "arcana": "minor", "suit": "wands", "number": 10, "sortOrder": 31 },
  { "slug": "page-of-wands", "name": "Page of Wands", "arcana": "minor", "suit": "wands", "number": 11, "sortOrder": 32 },
  { "slug": "knight-of-wands", "name": "Knight of Wands", "arcana": "minor", "suit": "wands", "number": 12, "sortOrder": 33 },
  { "slug": "queen-of-wands", "name": "Queen of Wands", "arcana": "minor", "suit": "wands", "number": 13, "sortOrder": 34 },
  { "slug": "king-of-wands", "name": "King of Wands", "arcana": "minor", "suit": "wands", "number": 14, "sortOrder": 35 },

  { "slug": "ace-of-cups", "name": "Ace of Cups", "arcana": "minor", "suit": "cups", "number": 1, "sortOrder": 36 },
  { "slug": "two-of-cups", "name": "Two of Cups", "arcana": "minor", "suit": "cups", "number": 2, "sortOrder": 37 },
  { "slug": "three-of-cups", "name": "Three of Cups", "arcana": "minor", "suit": "cups", "number": 3, "sortOrder": 38 },
  { "slug": "four-of-cups", "name": "Four of Cups", "arcana": "minor", "suit": "cups", "number": 4, "sortOrder": 39 },
  { "slug": "five-of-cups", "name": "Five of Cups", "arcana": "minor", "suit": "cups", "number": 5, "sortOrder": 40 },
  { "slug": "six-of-cups", "name": "Six of Cups", "arcana": "minor", "suit": "cups", "number": 6, "sortOrder": 41 },
  { "slug": "seven-of-cups", "name": "Seven of Cups", "arcana": "minor", "suit": "cups", "number": 7, "sortOrder": 42 },
  { "slug": "eight-of-cups", "name": "Eight of Cups", "arcana": "minor", "suit": "cups", "number": 8, "sortOrder": 43 },
  { "slug": "nine-of-cups", "name": "Nine of Cups", "arcana": "minor", "suit": "cups", "number": 9, "sortOrder": 44 },
  { "slug": "ten-of-cups", "name": "Ten of Cups", "arcana": "minor", "suit": "cups", "number": 10, "sortOrder": 45 },
  { "slug": "page-of-cups", "name": "Page of Cups", "arcana": "minor", "suit": "cups", "number": 11, "sortOrder": 46 },
  { "slug": "knight-of-cups", "name": "Knight of Cups", "arcana": "minor", "suit": "cups", "number": 12, "sortOrder": 47 },
  { "slug": "queen-of-cups", "name": "Queen of Cups", "arcana": "minor", "suit": "cups", "number": 13, "sortOrder": 48 },
  { "slug": "king-of-cups", "name": "King of Cups", "arcana": "minor", "suit": "cups", "number": 14, "sortOrder": 49 },

  { "slug": "ace-of-swords", "name": "Ace of Swords", "arcana": "minor", "suit": "swords", "number": 1, "sortOrder": 50 },
  { "slug": "two-of-swords", "name": "Two of Swords", "arcana": "minor", "suit": "swords", "number": 2, "sortOrder": 51 },
  { "slug": "three-of-swords", "name": "Three of Swords", "arcana": "minor", "suit": "swords", "number": 3, "sortOrder": 52 },
  { "slug": "four-of-swords", "name": "Four of Swords", "arcana": "minor", "suit": "swords", "number": 4, "sortOrder": 53 },
  { "slug": "five-of-swords", "name": "Five of Swords", "arcana": "minor", "suit": "swords", "number": 5, "sortOrder": 54 },
  { "slug": "six-of-swords", "name": "Six of Swords", "arcana": "minor", "suit": "swords", "number": 6, "sortOrder": 55 },
  { "slug": "seven-of-swords", "name": "Seven of Swords", "arcana": "minor", "suit": "swords", "number": 7, "sortOrder": 56 },
  { "slug": "eight-of-swords", "name": "Eight of Swords", "arcana": "minor", "suit": "swords", "number": 8, "sortOrder": 57 },
  { "slug": "nine-of-swords", "name": "Nine of Swords", "arcana": "minor", "suit": "swords", "number": 9, "sortOrder": 58 },
  { "slug": "ten-of-swords", "name": "Ten of Swords", "arcana": "minor", "suit": "swords", "number": 10, "sortOrder": 59 },
  { "slug": "page-of-swords", "name": "Page of Swords", "arcana": "minor", "suit": "swords", "number": 11, "sortOrder": 60 },
  { "slug": "knight-of-swords", "name": "Knight of Swords", "arcana": "minor", "suit": "swords", "number": 12, "sortOrder": 61 },
  { "slug": "queen-of-swords", "name": "Queen of Swords", "arcana": "minor", "suit": "swords", "number": 13, "sortOrder": 62 },
  { "slug": "king-of-swords", "name": "King of Swords", "arcana": "minor", "suit": "swords", "number": 14, "sortOrder": 63 },

  { "slug": "ace-of-pentacles", "name": "Ace of Pentacles", "arcana": "minor", "suit": "pentacles", "number": 1, "sortOrder": 64 },
  { "slug": "two-of-pentacles", "name": "Two of Pentacles", "arcana": "minor", "suit": "pentacles", "number": 2, "sortOrder": 65 },
  { "slug": "three-of-pentacles", "name": "Three of Pentacles", "arcana": "minor", "suit": "pentacles", "number": 3, "sortOrder": 66 },
  { "slug": "four-of-pentacles", "name": "Four of Pentacles", "arcana": "minor", "suit": "pentacles", "number": 4, "sortOrder": 67 },
  { "slug": "five-of-pentacles", "name": "Five of Pentacles", "arcana": "minor", "suit": "pentacles", "number": 5, "sortOrder": 68 },
  { "slug": "six-of-pentacles", "name": "Six of Pentacles", "arcana": "minor", "suit": "pentacles", "number": 6, "sortOrder": 69 },
  { "slug": "seven-of-pentacles", "name": "Seven of Pentacles", "arcana": "minor", "suit": "pentacles", "number": 7, "sortOrder": 70 },
  { "slug": "eight-of-pentacles", "name": "Eight of Pentacles", "arcana": "minor", "suit": "pentacles", "number": 8, "sortOrder": 71 },
  { "slug": "nine-of-pentacles", "name": "Nine of Pentacles", "arcana": "minor", "suit": "pentacles", "number": 9, "sortOrder": 72 },
  { "slug": "ten-of-pentacles", "name": "Ten of Pentacles", "arcana": "minor", "suit": "pentacles", "number": 10, "sortOrder": 73 },
  { "slug": "page-of-pentacles", "name": "Page of Pentacles", "arcana": "minor", "suit": "pentacles", "number": 11, "sortOrder": 74 },
  { "slug": "knight-of-pentacles", "name": "Knight of Pentacles", "arcana": "minor", "suit": "pentacles", "number": 12, "sortOrder": 75 },
  { "slug": "queen-of-pentacles", "name": "Queen of Pentacles", "arcana": "minor", "suit": "pentacles", "number": 13, "sortOrder": 76 },
  { "slug": "king-of-pentacles", "name": "King of Pentacles", "arcana": "minor", "suit": "pentacles", "number": 14, "sortOrder": 77 }
]
```

---

## Section 3: Card meanings (78 records × 17 fields) — needs generation

This is the long pole: 78 cards × 11 prose fields ≈ 860 written pieces (§12.1). One
`CardMeaningPayload` record per card, all required, no optional fields.

### 3.1 Voice rules (§6.9) — apply to every prose field below

| Do | Don't |
|---|---|
| Calm, plain, adult | Mystical cosplay ("The veil parts for thee…") |
| Conditional and honest — "this card often points toward…" | Deterministic — "you will receive money this month" |
| Specific | Vague enthusiasm ("what a powerful card!") |
| Sparse — most fields need fewer words than a first draft has | Explaining tarot-as-a-concept inside the copy |

Additional constraints specific to this content set:
- Never a flat prediction, ever — every meaning field is a *reflection*, not a forecast.
- `artworkDescription` is a distinct job from the others: it's a **VoiceOver accessibility
  description of what's depicted in the artwork itself** (figures, imagery, color, scene),
  not another phrasing of the card's meaning. Someone who cannot see the card should be
  able to picture it from this field alone.
- `keywords`: exactly 3, single words or short phrases, no sentences.
- `element`/`astrologicalAssociation`/`numerology`: these are traditional tarot
  correspondences (real esoteric convention, not invented per-card) — get them right
  against a standard reference (e.g. Rider-Waite-Smith correspondences), don't improvise.
- `relatedCards`: 2 slugs from the Section 2 list above, cards that traditionally pair or
  contrast with this one (thematically, numerologically, or by suit progression).

### 3.2 Correspondence reference table — ground truth, don't let the model guess these

`element`/`astrologicalAssociation`/`numerology` are the fields most likely to be
quietly wrong if generated freely — an LLM will produce something plausible-sounding for
every card whether or not it's actually correct, and wrong correspondences are exactly the
kind of error a casual review won't catch but an experienced reader will spot immediately
(§12.1's own stated risk). Paste this table into the prompt as fixed input, not something
to be generated.

**Major arcana (standard Golden Dawn / RWS correspondences — well-established, low
variance across schools):**

| Card | Element | Astrological association | Numerology |
|---|---|---|---|
| The Fool | Air | Uranus | 0 |
| The Magician | Air | Mercury | 1 |
| The High Priestess | Water | Moon | 2 |
| The Empress | Earth | Venus | 3 |
| The Emperor | Fire | Aries | 4 |
| The Hierophant | Earth | Taurus | 5 |
| The Lovers | Air | Gemini | 6 |
| The Chariot | Water | Cancer | 7 |
| Strength | Fire | Leo | 8 |
| The Hermit | Earth | Virgo | 9 |
| Wheel of Fortune | Fire | Jupiter | 10 |
| Justice | Air | Libra | 11 |
| The Hanged Man | Water | Neptune | 12 |
| Death | Water | Scorpio | 13 |
| Temperance | Fire | Sagittarius | 14 |
| The Devil | Earth | Capricorn | 15 |
| The Tower | Fire | Mars | 16 |
| The Star | Air | Aquarius | 17 |
| The Moon | Water | Pisces | 18 |
| The Sun | Fire | Sun | 19 |
| Judgement | Fire | Pluto | 20 |
| The World | Earth | Saturn | 21 |

**Minor arcana — element is fixed by suit, zero ambiguity:**

| Suit | Element |
|---|---|
| Wands | Fire |
| Cups | Water |
| Swords | Air |
| Pentacles | Earth |

**Minor arcana numerology** — the rank itself carries the traditional Pythagorean
significance; use this table for every suit (same meaning regardless of suit, the suit
only colors *what domain* it plays out in):

| Rank | Numerology theme |
|---|---|
| Ace (1) | Pure/raw beginning of the suit's energy |
| Two (2) | Choice, balance, partnership |
| Three (3) | Growth, first visible result |
| Four (4) | Stability, structure, sometimes stagnation |
| Five (5) | Conflict, disruption, change |
| Six (6) | Harmony, recovery, cooperation |
| Seven (7) | Reflection, reassessment |
| Eight (8) | Mastery, movement, momentum |
| Nine (9) | Near-completion, fulfillment or fatigue |
| Ten (10) | Culmination, the suit's story completed |
| Page (11) | Learning, curiosity, a beginner's stage of the suit |
| Knight (12) | Action, pursuit, the suit's energy in motion |
| Queen (13) | Mature, internalized mastery of the suit |
| King (14) | Mature, externalized/authoritative mastery of the suit |

**Minor arcana `astrologicalAssociation`** is the one field genuinely worth flagging as
lower-confidence: Golden Dawn tradition assigns each of the 36 numbered minor cards
(Two–Ten per suit) to a specific zodiac decan (e.g. "Mars in Scorpio" for a particular
Nine), and those 36 specific mappings are technical enough, and vary enough across
published sources, that stating them from memory here risks a subtle transcription error
neither of us would catch. Two honest options instead of guessing:
1. **Simplify**: use the suit's traditional ruling element+cardinal-sign association
   only (e.g. all Wands → fire signs Aries/Leo/Sagittarius as a set, without pinning an
   exact decan per card) — defensible, and what a lot of modern eclectic decks actually do.
2. **Get it right**: hand your generation model (or your editor) a proper Golden Dawn
   decan table as a separate, verified reference before generating this one field — don't
   let it free-associate.
Either way, treat this specific sub-field as needing the named editor's sign-off (§12.1's
D-4 requirement) more than any other field in this schema.

### 3.3 Schema

```
cardID              String    matches a "slug" from Section 2
deckID              String    "classic"
locale              String    "en"
keywords             [String] exactly 3
uprightMeaning       String   1-2 sentences
reversedMeaning      String   1-2 sentences — how the energy turns inward, blocks, or overextends
love                 String   1 sentence, this card in a relationships context
career               String   1 sentence, this card in a work context
money                String   1 sentence, this card in a finances context
personalGrowth       String   1 sentence, this card in an inner-growth context
spirituality         String   1 sentence, this card in a spiritual/inner-life context
symbolism            String   1-2 sentences, the imagery/motifs a reader would learn to recognize
longDescription      String   short paragraph (4-6 sentences), encyclopedia-entry length
artworkDescription   String   1-2 sentences, VoiceOver description of what's depicted (accessibility, not meaning)
element              String   traditional correspondence
astrologicalAssociation String traditional correspondence
numerology           String   traditional correspondence (numeral or brief phrase)
relatedCards          [String] exactly 2 slugs from Section 2
```

### 3.4 Worked example — calibrate every other card's tone against this one

```json
{
  "cardID": "the-fool",
  "deckID": "classic",
  "locale": "en",
  "keywords": ["beginnings", "openness", "leap of faith"],
  "uprightMeaning": "A step taken before every variable is known. This card often points toward a fresh start that asks for trust more than a plan — the readiness is in the willingness to move, not in having it all figured out.",
  "reversedMeaning": "Hesitation that's hardened into avoidance, or a leap taken without any grounding at all. The energy here often stalls between two extremes: too cautious to start, or too careless to notice the edge.",
  "love": "An openness to connection without needing to know where it leads yet.",
  "career": "A willingness to try the unfamiliar path, even without a guarantee it pays off.",
  "money": "A financial choice that trades certainty for possibility — worth naming honestly before acting on it.",
  "personalGrowth": "An invitation to trust your own judgment somewhere you haven't tested it before.",
  "spirituality": "The part of a spiritual life that begins before belief is fully formed.",
  "symbolism": "A figure steps toward a cliff's edge, unbothered, a small dog at their heel and a white rose in hand — the rose for innocence, the cliff for the unknown just ahead of the next step.",
  "longDescription": "The Fool opens the deck's major arcana at zero, not one — the card before the count starts. It carries none of the caution the numbered cards accumulate as the sequence goes on. Traditionally read as the impulse to begin: not recklessness exactly, but a kind of trust that doesn't ask to see the whole road before taking the first step on it. In a reading, it rarely answers a question directly so much as it reframes one — less 'will this work' and more 'are you willing to find out.' Its reversed form doesn't invert the meaning so much as freeze it: the same energy, unable to move.",
  "artworkDescription": "A young figure in bright clothing walks toward the edge of a cliff, face turned up toward the sun, a small white dog jumping at their feet. They carry a white rose in one hand and a small bundle on a stick over their shoulder. Mountains rise in the distance behind them.",
  "element": "Air",
  "astrologicalAssociation": "Uranus",
  "numerology": "0",
  "relatedCards": ["the-magician", "the-world"]
}
```

### 3.5 Generation workflow suggestion

1. Feed an LLM the voice rules (§3.1), the correspondence table (§3.2), the schema
   (§3.3), the worked example (§3.4), and one card's slug/name/arcana/suit/number at a
   time from Section 2 — one request per card keeps quality consistent and each response
   independently reviewable, rather than one giant batch request.
2. Validate every response against `docs/CardContent.schema.json` before it goes anywhere
   near a database.
3. Route the full 78-card draft to a real tarot-literate editor (§12.1's D-4 requirement)
   before it's live — this file gets you a reviewable first draft, not launch copy.
4. Populate your backend, bump `cardContentVersion` in the manifest, and verify against
   `docs/api-reference.md` §1.3's response shape.

---

## Section 4: Spreads — ready to use, no generation needed

All 7 P0 spreads (`docs/PRD-reference.md` §7.1: "One Card, Three Card (5 variants)" —
Daily Card is a distinct 8th entry-point sharing the one-card shape):

```json
{
  "spreadsVersion": "1.0.0",
  "spreads": [
    { "id": "daily-card", "name": "Daily Card", "cardCount": 1, "sortOrder": 0,
      "positions": [{ "index": 0, "label": "Today" }] },
    { "id": "one-card", "name": "One Card", "cardCount": 1, "sortOrder": 1,
      "positions": [{ "index": 0, "label": "Your question" }] },
    { "id": "past-present-future", "name": "Past / Present / Future", "cardCount": 3, "sortOrder": 2,
      "positions": [
        { "index": 0, "label": "Past" },
        { "index": 1, "label": "Present" },
        { "index": 2, "label": "Future" }
      ] },
    { "id": "situation-challenge-advice", "name": "Situation / Challenge / Advice", "cardCount": 3, "sortOrder": 3,
      "positions": [
        { "index": 0, "label": "Situation" },
        { "index": 1, "label": "Challenge" },
        { "index": 2, "label": "Advice" }
      ] },
    { "id": "mind-body-spirit", "name": "Mind / Body / Spirit", "cardCount": 3, "sortOrder": 4,
      "positions": [
        { "index": 0, "label": "Mind" },
        { "index": 1, "label": "Body" },
        { "index": 2, "label": "Spirit" }
      ] },
    { "id": "you-them-relationship", "name": "You / Them / The relationship", "cardCount": 3, "sortOrder": 5,
      "positions": [
        { "index": 0, "label": "You" },
        { "index": 1, "label": "Them" },
        { "index": 2, "label": "The relationship" }
      ] },
    { "id": "problem-cause-solution", "name": "Problem / Cause / Solution", "cardCount": 3, "sortOrder": 6,
      "positions": [
        { "index": 0, "label": "Problem" },
        { "index": 1, "label": "Cause" },
        { "index": 2, "label": "Solution" }
      ] }
  ]
}
```

---

## Section 5: Reflection prompts (~200 needed) — needs generation

Schema (`ReflectionPromptsPayload`): `{ "locale": "en", "prompts": [String] }` — a flat
list, generic (not card-specific), shown after any completed reading (§7.4).

**Voice:** same §6.9 rules as card meanings — invitational, never instructional. A
question the user answers for themselves, never advice. Client-side placeholder text
rotates from ~20 in the question field itself (different feature, same tone); this pool
of ~200 is the *post-reading* reflection prompt, shown one at a time.

**5 real, already-correct examples to calibrate against** (these five are genuinely
launch-quality already, not placeholders — pulled from `docs/content-api/samples/reflection-prompts.json`):

```json
[
  "What part of this reading feels most true to where you are right now?",
  "Is there a card here that surprised you? Why do you think it showed up?",
  "What would it look like to act on this reading over the next week?",
  "Which card are you most resistant to hearing right now?",
  "If a friend drew this same reading, what would you tell them?"
]
```

**Generation guidance for the remaining ~195:** vary the angle (some ask about a specific
card, some about the reading as a whole, some forward-looking, some about resistance/
surprise, some inviting a concrete next action) so the same handful don't repeat every
session — the client picks one at random per reading. Keep every prompt short enough to
read in one breath; this is a quiet moment, not a worksheet.

---

## Section 6: Crisis resources — real data for the markets this repo already covers

Per-market, independently updatable, **not** part of the install-time content bundle
(always fetched fresh — §9.5). `lastReviewedAt` must be kept current; do not launch a
market whose list is stale. **The numbers below are real, current, public crisis lines —
verify them again before you actually launch, don't trust a training-data snapshot for
something this safety-critical.**

```json
{
  "market": "US",
  "crisisResourcesVersion": "1.0.0",
  "lastReviewedAt": "2026-08-08",
  "resources": [
    { "name": "988 Suicide & Crisis Lifeline", "description": "Free, confidential support for people in suicidal crisis or emotional distress, 24/7.", "phone": "988", "sms": "988", "url": "https://988lifeline.org" },
    { "name": "Crisis Text Line", "description": "Free, 24/7 text-based crisis support.", "phone": null, "sms": "Text HOME to 741741", "url": "https://www.crisistextline.org" }
  ]
}
```

```json
{
  "market": "GB",
  "crisisResourcesVersion": "1.0.0",
  "lastReviewedAt": "2026-08-08",
  "resources": [
    { "name": "Samaritans", "description": "Free, confidential, 24/7 emotional support for anyone in distress.", "phone": "116 123", "sms": null, "url": "https://www.samaritans.org" },
    { "name": "Shout", "description": "Free, 24/7 text-based crisis support.", "phone": null, "sms": "Text SHOUT to 85258", "url": "https://giveusashout.org" }
  ]
}
```

```json
{
  "market": "default",
  "crisisResourcesVersion": "1.0.0",
  "lastReviewedAt": "2026-08-08",
  "resources": [
    { "name": "Find A Helpline", "description": "International directory of crisis lines by country.", "phone": null, "sms": null, "url": "https://findahelpline.com" },
    { "name": "International Association for Suicide Prevention", "description": "Directory of crisis centers worldwide.", "phone": null, "sms": null, "url": "https://www.iasp.info/resources/Crisis_Centres/" }
  ]
}
```

Additional markets (beyond US/GB/default) are explicitly a V1.2 localization workstream
per the PRD, not a P0 gap — don't add a market's list without the legal/safety review
§9.5 requires for it first.

---

## What this file doesn't cover

Encyclopedia lesson copy (§12.1 mentions it but doesn't spec it — no schema exists for it
yet in the client), App Store metadata strings (see `docs/privacy-and-app-store-metadata.md`
for the prohibited-word list those must respect), and the actual artwork asset pipeline
(§12.2 — a licensing/commissioning decision, not a data-generation one).
