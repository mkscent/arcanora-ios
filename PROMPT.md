Build the Content API backend for a tarot app called Arcanora, in Python + FastAPI. This
service previously existed and was lost; you are rebuilding it from a complete wire
contract and real seed data, both included in this repo under `spec/`. Read every file in
`spec/` before writing any code — don't start from assumptions about typical CMS APIs, the
contract has specific behaviors that differ from what you'd guess.

## Read first, in this order

1. `spec/api-reference.md` — §1 ("Content API") is the authoritative wire contract:
   every endpoint, query param, header, response shape, and error format. Sections 2
   ("AI Gateway") and 3 ("Safety Policy") describe a *different* service — ignore them,
   out of scope for this pass.
2. `spec/CardContent.schema.json` — the JSON Schema every card-meaning record must
   satisfy exactly.
3. `spec/content-api-README.md` — narrative context / rationale if `api-reference.md`
   leaves something ambiguous.
4. `spec/samples/*.json` — one canonical example response body per endpoint.
5. `spec/content-bundle/v0/` — the real seed data to serve (see "Seeding" below).
6. `spec/09-backend-content-api.md` — deployment/ops context, not required for the wire
   contract itself but useful for storage-model framing.

## Known documentation bug — do not copy this mistake

`api-reference.md` §1.3's JSON *sample* shows card records with `cardId`/`deckId`
(lowercase `d`). That's wrong — it's describing a since-fixed deployment deviation, not
the recommended shape. The canonical field names are `cardID`/`deckID` (capital `ID`),
confirmed by:
- `spec/CardContent.schema.json` (requires `cardID`, `deckID`)
- every file in `spec/content-bundle/v0/meanings/en/classic/*.json` (uses `cardID`/`deckID`)

Serve `cardID`/`deckID`. Do not serve `cardId`/`deckId`.

## Endpoints (all under base path `/v1/content`, no auth on any of them)

1. `GET /v1/content/manifest?locale={locale}` — §1.2
2. `GET /v1/content/cards?locale={locale}&since={version}` — §1.3 (returns card
   *meanings*, shape = `CardContent.schema.json` + collection-level `cardContentVersion`)
3. `GET /v1/content/spreads?since={version}` — §1.4
4. `GET /v1/content/reflection-prompts?locale={locale}&since={version}` — §1.5
5. `GET /v1/content/crisis-resources?market={market}` — §1.6

## Contract behaviors that are easy to get wrong

- **`since=` is collection-level and all-or-nothing**, not a per-record diff. If `since`
  is omitted, or doesn't exactly equal the endpoint's current collection version, return
  the FULL collection. If it exactly matches, return an empty array for that collection
  (e.g. `{"cardContentVersion": "...", "cards": []}`) — never `304`, never `404`. There is
  no partial delta, even though the manifest lists per-record versions.
- **Versions are opaque strings**, not semver — compare only for exact equality, never
  parse or order them.
- **Headers matter**: manifest → `Cache-Control: public, max-age=300`; cards/spreads/
  reflection-prompts → `Cache-Control: public, max-age=86400`; crisis-resources →
  `Cache-Control: public, max-age=3600`. Each also sets `ETag: "<that collection's
  version>"`.
- **Errors** are always `{"error": {"code": "...", "message": "..."}}` with a real HTTP
  status (400 for malformed params like an unrecognized market, 404 for a genuinely
  unknown locale with no fallback). See §1.7 and `spec/samples/error-responses.json`.
- **`crisis-resources` is not part of the versioned content bundle** — it's fetched fresh
  at point of use, keyed by `market`, always includes `lastReviewedAt`, and an
  unrecognized market falls back to `market: "default"` with the same shape (see
  `spec/samples/crisis-resources-*.json` for all three variants already provided).

## Seeding real data

`spec/content-bundle/v0/` is the actual install-time content bundle from the shipped iOS
app — use it as your seed data, don't invent placeholder content of your own:

- `deck.json` → the one deck record (not separately exposed by any documented endpoint —
  only used for the manifest's `deckSlug`)
- `cards.json` → card identity/ordering (also not separately exposed via a documented
  endpoint — for reference only, the shipped client never fetches it over the network)
- `meanings/en/classic/*.json` → 78 files, one per card, already conforming to
  `CardContent.schema.json` — this is the seed for `GET /v1/content/cards`. Note: the
  `keywords`/`uprightMeaning`/etc. text is `[PLACEHOLDER]` fixture prose, not final
  authored copy — that's expected, carry it through as-is, don't try to write real tarot
  content.
- `spreads.json` → seed for `GET /v1/content/spreads`.
- `reflection-prompts/en.json` → 200 prompts, seed for `GET /v1/content/reflection-prompts`.
- `manifest.json` → shows the exact per-record + per-collection version numbers this
  bundle was shipped with (all `"1.0.0"`) — use these as your initial collection
  versions so a fresh server matches what the app already has cached, rather than forcing
  every install to re-download on first contact.
- Crisis resources have no bundled source (by design, per contract) — seed from
  `spec/samples/crisis-resources-us.json`, `-gb.json`, and `-default.json` directly.

Storage: keep this simple — serving versioned JSON straight off disk (or loaded into
memory at startup) is sufficient for v1, matching the "versioned files in object storage"
model `spec/09-backend-content-api.md` describes. Don't reach for a database unless you
have a specific reason to.

## Out of scope for this pass

No auth, no AI Gateway, no Safety Policy classifier, no CDN/edge deployment config. Just
the five Content API endpoints, correct against the contract above.

## Deliverables

- FastAPI app with the five endpoints, seeded from `spec/content-bundle/v0/`
- Pydantic models mirroring `CardContent.schema.json` and the other response shapes
- Tests covering: full fetch, `since=` current (empty array), `since=` stale/unknown
  (full collection), unrecognized `market` (falls back to default), unrecognized `locale`
  (404 with the documented error shape)
- A short README noting this was rebuilt from `arcanora-ios`'s `docs/api-reference.md`
  and that the AI Gateway / Safety Policy services are separate, not-yet-built work
  described in the same source repo's `docs/api-reference.md` §2–3

Once built, show me example `curl` calls against a locally running instance for all five
endpoints so I can diff the responses against `spec/samples/*.json` by eye.
