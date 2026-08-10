#!/usr/bin/env python3
"""
validate_card_meanings.py

Validates AI-generated CardMeaningPayload JSON against the schema, the known 78-card
slug set, and the fixed correspondence table in docs/content-seed-data.md §3.2 — before
any of it goes near a database. Catches the errors a careful prompt doesn't guarantee
against: missing/extra fields, wrong keyword/relatedCards counts, invalid slugs,
deterministic language the voice rules forbid, and wrong element/astrology/numerology
on major arcana cards (those 22 rows are fixed, not creative — any mismatch is a bug).

No third-party dependencies — stdlib only, so there's nothing to install.

Usage:
    python3 scripts/validate_card_meanings.py path/to/batch1.json path/to/batch2.json ...

Accepts either a JSON array of CardMeaningPayload objects, or a single object, per file.
Exits non-zero if anything fails, so it's CI/pre-commit friendly.
"""

import json
import sys
from pathlib import Path

REQUIRED_FIELDS = {
    "cardID": str,
    "deckID": str,
    "locale": str,
    "keywords": list,
    "uprightMeaning": str,
    "reversedMeaning": str,
    "love": str,
    "career": str,
    "money": str,
    "personalGrowth": str,
    "spirituality": str,
    "symbolism": str,
    "longDescription": str,
    "artworkDescription": str,
    "element": str,
    "astrologicalAssociation": str,
    "numerology": str,
    "relatedCards": list,
}

PROSE_FIELDS = [
    "uprightMeaning", "reversedMeaning", "love", "career", "money",
    "personalGrowth", "spirituality", "symbolism", "longDescription",
]

# The full 78-card slug set (Section 2 of docs/content-seed-data.md) — kept in sync by hand.
ALL_SLUGS = {
    "the-fool", "the-magician", "the-high-priestess", "the-empress", "the-emperor",
    "the-hierophant", "the-lovers", "the-chariot", "strength", "the-hermit",
    "wheel-of-fortune", "justice", "the-hanged-man", "death", "temperance",
    "the-devil", "the-tower", "the-star", "the-moon", "the-sun", "judgement", "the-world",
}
for suit in ("wands", "cups", "swords", "pentacles"):
    ranks = ["ace", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten",
             "page", "knight", "queen", "king"]
    for rank in ranks:
        ALL_SLUGS.add(f"{rank}-of-{suit}")

assert len(ALL_SLUGS) == 78, f"internal error: expected 78 slugs, built {len(ALL_SLUGS)}"

# Major-arcana ground truth — docs/content-seed-data.md §3.2. Any mismatch here is not a
# style choice, it's wrong.
MAJOR_ARCANA_CORRESPONDENCES = {
    "the-fool": ("Air", "Uranus", "0"),
    "the-magician": ("Air", "Mercury", "1"),
    "the-high-priestess": ("Water", "Moon", "2"),
    "the-empress": ("Earth", "Venus", "3"),
    "the-emperor": ("Fire", "Aries", "4"),
    "the-hierophant": ("Earth", "Taurus", "5"),
    "the-lovers": ("Air", "Gemini", "6"),
    "the-chariot": ("Water", "Cancer", "7"),
    "strength": ("Fire", "Leo", "8"),
    "the-hermit": ("Earth", "Virgo", "9"),
    "wheel-of-fortune": ("Fire", "Jupiter", "10"),
    "justice": ("Air", "Libra", "11"),
    "the-hanged-man": ("Water", "Neptune", "12"),
    "death": ("Water", "Scorpio", "13"),
    "temperance": ("Fire", "Sagittarius", "14"),
    "the-devil": ("Earth", "Capricorn", "15"),
    "the-tower": ("Fire", "Mars", "16"),
    "the-star": ("Air", "Aquarius", "17"),
    "the-moon": ("Water", "Pisces", "18"),
    "the-sun": ("Fire", "Sun", "19"),
    "judgement": ("Fire", "Pluto", "20"),
    "the-world": ("Earth", "Saturn", "21"),
}

SUIT_ELEMENTS = {"wands": "Fire", "cups": "Water", "swords": "Air", "pentacles": "Earth"}

# Same forbidden-phrase spirit as docs/safety-policy/samples/forbidden-phrases.json,
# applied here because §6.9's "never deterministic" rule applies to card meanings too,
# not only AI-generated interpretations.
FORBIDDEN_PHRASES = [
    "you will", "this means you are", "the cards say", "you will find that",
    "you are going to", "this guarantees", "definitely will",
]


class Issue:
    def __init__(self, card_id, message):
        self.card_id = card_id
        self.message = message

    def __str__(self):
        return f"[{self.card_id or '?'}] {self.message}"


def load_records(path):
    with open(path, "r", encoding="utf-8") as f:
        data = json.load(f)
    if isinstance(data, dict):
        return [data]
    if isinstance(data, list):
        return data
    raise ValueError(f"{path}: top-level JSON must be an object or array of objects")


def validate_record(record):
    issues = []
    card_id = record.get("cardID", None)

    # 1. Field presence + type
    missing = [k for k in REQUIRED_FIELDS if k not in record]
    if missing:
        issues.append(Issue(card_id, f"missing fields: {missing}"))
    extra = [k for k in record if k not in REQUIRED_FIELDS]
    if extra:
        issues.append(Issue(card_id, f"unexpected extra fields: {extra}"))
    for key, expected_type in REQUIRED_FIELDS.items():
        if key in record and not isinstance(record[key], expected_type):
            issues.append(Issue(card_id, f"field '{key}' should be {expected_type.__name__}, got {type(record[key]).__name__}"))

    if card_id is None:
        return issues  # can't do the rest without a valid cardID

    # 2. cardID is a real slug
    if card_id not in ALL_SLUGS:
        issues.append(Issue(card_id, "cardID is not one of the 78 known slugs — typo?"))

    # 3. keywords: exactly 3
    keywords = record.get("keywords")
    if isinstance(keywords, list) and len(keywords) != 3:
        issues.append(Issue(card_id, f"keywords should have exactly 3 entries, has {len(keywords)}"))

    # 4. relatedCards: exactly 2, valid slugs, not self-referential
    related = record.get("relatedCards")
    if isinstance(related, list):
        if len(related) != 2:
            issues.append(Issue(card_id, f"relatedCards should have exactly 2 entries, has {len(related)}"))
        for r in related:
            if r == card_id:
                issues.append(Issue(card_id, "relatedCards references itself"))
            elif r not in ALL_SLUGS:
                issues.append(Issue(card_id, f"relatedCards entry '{r}' is not a known slug"))

    # 5. Forbidden deterministic phrasing (§6.9)
    for field in PROSE_FIELDS:
        text = record.get(field, "")
        if not isinstance(text, str):
            continue
        lowered = text.lower()
        for phrase in FORBIDDEN_PHRASES:
            if phrase in lowered:
                issues.append(Issue(card_id, f"field '{field}' contains forbidden deterministic phrase: \"{phrase}\""))

    # 6. Leftover placeholder text
    for field in REQUIRED_FIELDS:
        val = record.get(field)
        if isinstance(val, str) and ("[PLACEHOLDER]" in val.upper() or "[SAMPLE]" in val.upper()):
            issues.append(Issue(card_id, f"field '{field}' still contains placeholder marker text"))

    # 7. Major arcana correspondence ground truth
    if card_id in MAJOR_ARCANA_CORRESPONDENCES:
        expected_element, expected_astro, expected_numerology = MAJOR_ARCANA_CORRESPONDENCES[card_id]
        if record.get("element") != expected_element:
            issues.append(Issue(card_id, f"element should be '{expected_element}', got '{record.get('element')}'"))
        if record.get("astrologicalAssociation") != expected_astro:
            issues.append(Issue(card_id, f"astrologicalAssociation should be '{expected_astro}', got '{record.get('astrologicalAssociation')}'"))
        if record.get("numerology") != expected_numerology:
            issues.append(Issue(card_id, f"numerology should be '{expected_numerology}', got '{record.get('numerology')}'"))
    else:
        # Minor arcana: element must match its suit exactly.
        for suit, element in SUIT_ELEMENTS.items():
            if card_id.endswith(f"-of-{suit}") and record.get("element") != element:
                issues.append(Issue(card_id, f"element should be '{element}' (suit={suit}), got '{record.get('element')}'"))

    return issues


def main(argv):
    if not argv:
        print(__doc__)
        return 1

    all_records = []
    all_issues = []

    for path in argv:
        try:
            records = load_records(path)
        except (OSError, json.JSONDecodeError, ValueError) as e:
            print(f"FAIL  {path}: could not load — {e}")
            return 1
        for record in records:
            all_records.append(record)
            all_issues.extend(validate_record(record))

    # 8. Coverage across all files together: every slug present exactly once.
    seen_ids = [r.get("cardID") for r in all_records if isinstance(r.get("cardID"), str)]
    seen_set = set(seen_ids)
    duplicates = {cid for cid in seen_ids if seen_ids.count(cid) > 1}
    missing_cards = ALL_SLUGS - seen_set
    unknown_cards = seen_set - ALL_SLUGS

    if duplicates:
        all_issues.append(Issue(None, f"duplicate cardID(s) across input files: {sorted(duplicates)}"))
    if missing_cards:
        all_issues.append(Issue(None, f"missing {len(missing_cards)} card(s) — not covered by any input file: {sorted(missing_cards)}"))
    if unknown_cards:
        all_issues.append(Issue(None, f"unknown cardID(s) not in the 78-card set: {sorted(unknown_cards)}"))

    print(f"Checked {len(all_records)} record(s) across {len(argv)} file(s).")
    if all_issues:
        print(f"\n{len(all_issues)} issue(s) found:\n")
        for issue in all_issues:
            print(f"  - {issue}")
        print(f"\nFAIL — fix the above before importing into the backend.")
        return 1

    print("PASS — schema, coverage, correspondences, and forbidden-phrase checks all clean.")
    print("This does NOT check tarot-domain correctness of the prose fields themselves —")
    print("that still needs the named editor's review per §12.1's D-4 requirement.")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
