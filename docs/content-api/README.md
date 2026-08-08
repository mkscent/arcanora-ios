# Content API — contract & sample responses

Reference for implementing `implementation/09-backend-content-api.md` as a standalone
service. This is **not** wired into the app — it's the contract the iOS client already
codes against (file 02 / file 09's prerequisite), plus dummy fixtures to build and test
the real backend against before it exists.

Client-side code that must match this contract byte-for-byte:
- `Arcanora/Content/Services/ContentAPIClient.swift` (`RemoteContentAPIClient`, currently
  pointed at `https://content.arcanora.invalid/v1/` as a placeholder host)
- `Arcanora/Content/Models/ContentManifest.swift`
- `Arcanora/Content/Models/CardMeaningPayload.swift`
- `Arcanora/Content/Models/SpreadPayload.swift`
- `Arcanora/Content/Models/ReflectionPromptsPayload.swift`
- `docs/CardContent.schema.json` — the JSON Schema each `CardMeaning` record must satisfy

Scope, out-of-scope, and non-functional requirements (caching, versioning, trademark
check, monitoring) are all specified in `implementation/09-backend-content-api.md` — this
doc only nails down the wire format so the two sides can be built independently.

## Base URL

```
https://content.arcanora.invalid/v1
```

(`.invalid` is the RFC 2606 reserved placeholder TLD used everywhere in this codebase for
not-yet-real hosts — swap for the real deployed host when it exists.)

## Versioning model

Every record and every content type carries an opaque **version string** (treat it as a
content hash / ETag, not a semver you need to parse — the client only ever compares it for
equality, never orders it). `since=` is "the version string the client already has"; the
server decides what counts as newer. Samples below use short hash-like strings
(`"a3f9c21"`) to make that explicit — any stable, opaque string works.

Two versioning granularities exist side by side, and both must be served:

1. **Per-record** (`ContentManifestRecord.version`) — what the *manifest* endpoint returns
   today, and what `RemoteContentAPIClient`/`ContentUpdateService` already diff against
   client-side, record by record. This is the one the shipped app actually depends on.
2. **Per-collection** (`cardContentVersion`, `spreadsVersion`, `reflectionPromptsVersion`,
   `crisisResourcesVersion`) — the coarser "did anything in this bucket change at all"
   number the implementation brief's endpoint descriptions (`since={version}` on
   `/content/cards`, `/content/spreads`, etc.) are written against.

Both are included in the manifest response (see `samples/manifest.json`) so either
integration style works. The per-record list is the one the current client actually reads;
the four `*Version` fields are extra keys the client's `Decodable` conformance will ignore
harmlessly.

## Endpoints

### `GET /v1/content/manifest?locale={locale}`

Returns current versions for everything: the flat per-record list (`records`) the shipped
client diffs against, plus per-collection versions for the coarser REST-style endpoints
below.

Sample: [`samples/manifest.json`](samples/manifest.json) — abbreviated to 3 of the 78
`cardMeaning` records for readability; a real response lists all of them (mirroring
`Content/Bundled/v0/manifest.json`'s shape today).

Headers: `Cache-Control: public, max-age=300`, `ETag: "<contentVersion>"`. Short TTL
relative to content bundles below — this is the thing clients poll to decide whether to
fetch anything else at all.

### `GET /v1/content/cards?locale={locale}&since={version}`

Full set of `CardMeaning` records (each matching `CardMeaningPayload` / the JSON Schema
exactly) when `since` is omitted or stale; only changed records when `since` matches a
known prior `cardContentVersion`.

- Full fetch sample: [`samples/cards-full.json`](samples/cards-full.json) (3 of the 78
  cards shown — same shape repeats for the rest)
- Delta sample: [`samples/cards-delta.json`](samples/cards-delta.json) (one card changed
  since the version in `manifest.json`)

Headers: `Cache-Control: public, max-age=86400`, `ETag: "<cardContentVersion>"`.

### `GET /v1/content/spreads?since={version}`

`Spread`/`SpreadPosition` data. Locale-independent structurally, but `positions[].label`
is display text — a future non-English locale means new spreads content, not a new field.

Sample: [`samples/spreads.json`](samples/spreads.json)

Headers: `Cache-Control: public, max-age=86400`, `ETag: "<spreadsVersion>"`.

### `GET /v1/content/reflection-prompts?locale={locale}&since={version}`

Sample: [`samples/reflection-prompts.json`](samples/reflection-prompts.json) (5 of the
~200-prompt pool shown)

Headers: `Cache-Control: public, max-age=86400`, `ETag: "<reflectionPromptsVersion>"`.

### `GET /v1/content/crisis-resources?market={market}`

Per-market crisis resource list (§9.5). Independently updatable, must carry a
`lastReviewedAt` date, and is **not** part of the install-time bundle (file 02) — it's
always fetched fresh/cached at point of use, not diffed record-by-record like the other
types.

Samples:
[`samples/crisis-resources-us.json`](samples/crisis-resources-us.json),
[`samples/crisis-resources-gb.json`](samples/crisis-resources-gb.json),
[`samples/crisis-resources-default.json`](samples/crisis-resources-default.json)
(unrecognized/unlaunched market fallback)

Headers: `Cache-Control: public, max-age=3600` — shorter TTL than other content types,
since this is the one category that may need same-day emergency correction.

**The numbers in these samples (988, Samaritans 116 123, etc.) are real, current, public
crisis lines — not placeholders — but the list itself is a minimal starting point, not a
reviewed launch list. Do not ship a market without the legal/safety review §9.5 requires.**

## Error shape

Sample: [`samples/error-responses.json`](samples/error-responses.json) — plain
`{ "error": { "code": ..., "message": ... } }`, nothing app-specific decodes this today
(the client's error handling is generic network-failure handling), so any conventional
JSON error body is fine as long as the status code is right (400 for a malformed `market`
etc., 404 for a genuinely unknown route/locale with no fallback, never for a normal
empty-delta response — that's 200 with `[]`).

## Things NOT covered here (see the implementation brief)

- CDN/edge deployment, actual object storage backing, trademark-check CI script,
  operational monitoring (request volume, cache hit rate, manifest staleness) — all
  implementation details of the real service, not part of the wire contract.
- Auth: none. Every response here is identical for every caller, no per-user data ever
  flows through this API (§16.3).
