# Backend content API

## PRD references
§16.1 Division of responsibility, §16.3 Backend (Content API bullet). `docs/PRD-reference.md`
lines ~1082–1163.

## Goal
Build the stateless, versioned Content API: card content, spread definitions, reflection
prompts, and crisis resource lists, served as a cacheable CDN-fronted bundle with an
update manifest. This is the server-side counterpart to file 02's client pipeline.

## Prerequisites
File 02 (defines the exact JSON schema this API must serve — do not diverge from it).

## Scope
In scope: manifest endpoint, versioned content bundle endpoints (card content, spreads,
reflection prompts, crisis resources), CDN caching headers, locale parameterization.
Out of scope: the AI gateway (file 10 — entirely separate service), any user-specific
data (this API is identical for every user, by design — §16.3).

## Data model touched
None from §11.2 — this API serves shared static content, not user data. Backing store
is versioned files in object storage or a minimal Postgres table per §16.3 ("could
plausibly be replaced by versioned files").

## Implementation steps
1. Stand up a single stateless service (no session state, no per-user logic) with these
   endpoints:
   - `GET /v1/content/manifest?locale={locale}` — returns current version numbers per
     content type (`cardContent`, `spreads`, `reflectionPrompts`, `crisisResources`) so
     the client (file 02's `ContentUpdateService`) can diff against its local version and
     fetch only what changed.
   - `GET /v1/content/cards?locale={locale}&since={version}` — returns the delta (or full
     set if `since` is omitted/stale) of `CardMeaning` records matching file 02's schema
     exactly.
   - `GET /v1/content/spreads?since={version}` — `Spread`/`SpreadPosition` records as
     data, matching file 03's spread-as-data model (locale-independent — spread
     structure doesn't change per locale, only position label text does, so still route
     label text through the locale param).
   - `GET /v1/content/reflection-prompts?locale={locale}&since={version}` — the ~200
     reflection prompt pool.
   - `GET /v1/content/crisis-resources?market={market}` — per-market crisis resource
     lists (§9.5), independently updatable without an app release, reviewed before each
     market launch.
2. Front all endpoints with a CDN; set aggressive cache headers (`Cache-Control:
   public, max-age=...` plus an `ETag`/version-based invalidation scheme) since content
   is identical for every user and changes infrequently.
3. Version every content type independently — a card-content update should not force a
   full spreads/prompts re-fetch, and vice versa. The manifest response must let the
   client make that per-type decision (matches file 02 step 5's delta-fetch requirement).
4. Support locale parameterization on every endpoint that carries authored text
   (`cardContent`, `reflectionPrompts`, `crisisResources`), matching `CardMeaning`'s
   `(deckID, locale)` keying from file 01/02. P0 ships one locale; the API contract must
   already support adding a locale as a content-only change (§18.4) — no endpoint
   signature change required to add a second locale later.
5. Enforce trademark constraints (§12.2) at the content-serving layer too — validate that
   no served string contains "Rider-Waite" as a deck/product identifier (a lightweight
   CI check against the source content files is sufficient; this isn't a runtime filter).
6. Keep this service genuinely separate from the AI gateway (file 10) — no shared
   deployment, no shared rate-limiting state, no shared code path beyond a common HTTP
   framework if convenient. §16.3 is explicit that these are two distinct responsibilities
   ("two endpoints and a bucket," not one monolith).
7. Add basic operational monitoring: request volume, cache hit rate, and manifest-version
   staleness (are clients successfully picking up new versions) — no per-user tracking,
   since there are no per-user identifiers to track here.

## Key specs to honor
Fully stateless — no user data, no auth required to read (public, cacheable content).
CDN-fronted. Independent versioning per content type. Locale-parameterized from day one
even with one locale live. Crisis resource lists must be updatable without an app
release and reviewed per-market before that market's launch (§9.5, §18.4).

## Acceptance criteria
Derived (§21 doesn't cover backend content serving directly):
- Given a client requests the manifest, when a new card-content version is published,
  then the manifest reflects it within the CDN's cache TTL without requiring a deploy of
  any client-facing app code.
- Given a client requests `/v1/content/cards?since={staleVersion}`, then only records
  changed since that version are returned, not the full 78-card set.
- Given a new locale's content files are added to the backing store, when the manifest
  is queried with that locale, then it serves correctly with zero endpoint/API changes.
- Given the crisis-resources endpoint, when queried per market, then it returns a
  market-specific list, confirmed reviewed (this is a process check, not a code check —
  log the last-reviewed date alongside the resource list so file 11/18 can display or
  audit it).
- Given any served content string, when scanned, then it never contains "Rider-Waite" as
  a deck identifier.

## Open decisions
None directly — this file has no dependency on unresolved §20 items, though its content
is only as good as file 02/12's underlying authored content (D-4) and artwork (D-5).
