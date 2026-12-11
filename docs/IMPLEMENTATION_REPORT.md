# Scoutship — Implementation Report

**Date:** Sat Dec 05 2026  
**Repository:** `github.com/SaiCanCode/scoutship`  
**Branch:** `main`  
**Scope:** All three PRs (crowd-submission pipeline, review fixes, rate limiting, config validation, fingerprint fix)

---

## Summary of work

All stub endpoints in `cmd/api/main.go` are implemented, the crowd-submission pipeline is end-to-end, security-relevant SQL guards are covered by live-DB integration tests, rate limiting is active, and a startup sanity check surfaces a malformed Gemini key. All builds, vet checks, formatting, and tests pass.

---

## PR1 — Crowd-submission pipeline (foundational)

### New packages

| Package | File(s) | Purpose |
|---------|---------|---------|
| `internal/vision` | `internal/vision/gemini.go` | Wraps Gemini `generateContent` REST endpoint. Plain `http.Client` (no SDK). Strict JSON prompt, `responseMimeType: application/json`, temperature 0. Non-JSON / blocked / errored responses become errors — never a crash, never fabricated fields. |
| `internal/phash` | `internal/phash/phash.go` | Perceptual hashing via `github.com/corona10/goimagehash` (`PerceptionHash`). Returns bare 16-char hex. Hamming-distance `Distance()` comparison. Registers jpeg/png/gif decoders (the library doesn't do this itself). |
| `internal/submissions` | `internal/submissions/model.go`, `internal/submissions/repository.go` | Mirrors `internal/postings/` structure exactly. `Repository` wraps `*pgxpool.Pool`. Methods: `Create`, `FindNearDuplicate`, `ListPending`, `Approve`, `Reject`, `Find`, `SetParsedPostingID`. |

### New migrations

| # | File | Change |
|---|------|--------|
| 0004 | `internal/db/migrations/0004_submission_image_path.up.sql` | `ALTER TABLE submissions ADD COLUMN image_path TEXT` (nullable) |
| 0005 | `internal/db/migrations/0005_submission_parsed_fields.up.sql` | `ALTER TABLE submissions ADD COLUMN parsed_fields JSONB` (nullable) — frozen Gemini extraction captured at submit time |

### Endpoints implemented

| Endpoint | Auth | Behaviour |
|----------|------|-----------|
| `POST /submissions` | any logged-in user | multipart `text` and/or `image` (≥1 required). Order: phash → near-dup check (409 `{"duplicate_of": id}`, **before** Gemini) → save image to `./uploads/submissions/<uuid>.jpg` → Gemini extract → insert. Gemini failure logs and continues with empty parsed fields (placeholder raw_text for image-only). |
| `GET /admin/submissions` | reviewer/admin | Pending queue, oldest first. `?limit=` 1–500, default 100. Includes `image_path` and `parsed_fields`. |
| `POST /admin/submissions/{id}/approve` | reviewer/admin | Status-guarded approve (`AND status='pending_review'`), then creates postings row from frozen parsed fields. Returns `{"posting_id": n}`. |
| `POST /admin/submissions/{id}/reject` | reviewer/admin | Status-guarded reject. Returns `{"status": "rejected"}`. |
| `POST /postings/{id}/repost` | `can_repost` flag | Stamps `reposted_by`/`reposted_at`. Refuses rejected postings. |
| `POST /saved-searches` | any logged-in user | Inserts against `saved_searches` columns from migration 0001. |
| `POST /admin/sources` | admin | Inserts against `sources` columns; validates `source_type` against CHECK constraint. |
| `PATCH /admin/users/{id}/role` | admin | Updates `users.role` / `users.can_repost`. Guards against demoting the last admin. |

### Supporting changes

- `internal/postings/model.go` — added `Fingerprint()` (exported, moved from unexported scraper-internal), `SourceTypeCrowdSubmission` constant, required imports.
- `internal/postings/repository.go` — added `MarkReposted`, `FindByID`, `FindByFingerprint`, `CrowdSubmissionSourceID`, `ErrNotFound`.
- `internal/scrapers/jobberman/scraper.go` — reuses exported `postings.Fingerprint()`; removed duplicate unexported `fingerprint()`.
- `cmd/api/main.go` — wired `submissionsRepo`, `visionClient`, all route handlers, replaced `TODO` stubs.
- `cmd/api/handlers_submissions.go`, `handlers_repost.go`, `handlers_crud.go`, `helpers.go` — new handler files.
- `cmd/api/main.go` — Item 5 startup WARN (see PR2).
- `.gitignore` — added `uploads/`.
- `.env.example` — documented `JWT_SECRET` and `GEMINI_API_KEY`.

### Design decisions (recorded in docs/PR-crowd-submissions.md)

1. Parsed fields are **persisted at submit time** (migration 0005), not re-extracted at approve — no second Gemini call, no drift.
2. `Fingerprint()` moved to `internal/postings` as the single canonical implementation.
3. `CrowdSubmissionSourceID` self-seeds the `crowd_submission` sources row on first approve.
4. Duplicate check **fails closed** (lookup error → 500, never bypass).
5. Undecodable images are **rejected**, not stored un-hashed.
6. Image-only submissions get a `raw_text` placeholder if Gemini fails (schema NOT NULL).
7. `duplicate_of` points at the earliest submission (id ASC).

---

## PR2 — Review fixes (dedup conflict, fingerprint verification, integration tests, rate limiting, config key check)

### Item 1: Dedup-conflict handling on approve ✅

**Problem:** `postings.Upsert` does `ON CONFLICT (fingerprint) DO NOTHING RETURNING id`. On fingerprint collision, no row is returned and `Scan(&id)` fails with `pgx.ErrNoRows` → 500.

**Fix:** `cmd/api/handlers_submissions.go` — `createPostingFromSubmission` now calls `Upsert` first. On `pgx.ErrNoRows`, it calls `FindByFingerprint` to get the existing posting's ID, marks the submission `approved` with `parsed_posting_id` pointing at the existing posting, and returns:

```json
{"posting_id": <existing id>, "note": "merged with existing posting"}
```

instead of a 500.

**Test:** `TestApproveMergesWithExistingPosting` (integration, live Postgres) — seeds a posting, creates a crowd submission with matching fingerprint, approves, asserts response points at existing posting with merge note.

### Item 2: Fingerprint correctness verified ✅

**Fix:** `internal/postings/fingerprint_test.go` — 5 hardcoded test vectors computed by running the old scraper-internal logic side-by-side with the new exported `postings.Fingerprint()`:

| company | title | location | expected hash |
|---------|-------|----------|---------------|
| Google | Software Engineer | Mountain View | c4390a95...f2a5 |
| GOOGLE | SOFTWARE ENGINEER | MOUNTAIN VIEW | c4390a95...f2a5 |
| "  Google  " | "  Software  Engineer  " | "  Mountain  View  " | c4390a95...f2a5 |
| Google | Software Engineer | "" | 4d6b4af1...eb10326 |
| München Tech | Software Engineer | München | bb52fe75...dd2223e |

Any future drift in `Fingerprint()` fails this test.

### Item 3: Integration tests against live Postgres ✅

**Fix:** `cmd/api/handlers_integration_test.go` — tests run against a real throwaway `scoutship_test` database (dropped/recreated each run, all 5 migrations applied):

| Test | What it verifies |
|------|------------------|
| `TestApproveTwiceReturns4xx` | First approve → 200; second approve → 4xx (not 200, not 500) because `WHERE status='pending_review'` no longer matches |
| `TestDemoteLastAdminRefused` | Only-admin demote → 4xx; after creating second admin, demote → 200 |
| `TestApproveMergesWithExistingPosting` | Fingerprint-conflict merge → existing posting ID + note |

**Supporting:** `internal/auth/context.go` — added `WithTestIdentity()` test helper (injects claims without a JWT).

### Item 4: Rate limiting ✅

**Fix:** `cmd/api/main.go` — `go-chi/httprate` middleware:

| Endpoint | Limit | Window | Key |
|----------|-------|--------|-----|
| `/postings` (public, read) | 100 req | 15 min | IP |
| `/submissions` (spam vector — image + paid Gemini) | 5 req | 1 hour | authenticated user ID |
| `/saved-searches` | 20 req | 1 hour | authenticated user ID |

Per-user limits keyed by `auth.UserIDFromContext` (not IP). Applied as `r.With(...)` middleware in route groups, not inside handlers.

**Tests:** `cmd/api/handlers_ratelimit_test.go` — `TestSubmissionRateLimit` (6th call → 429), `TestSubmissionRateLimitPerUser` (different user unaffected).

**Dependency:** `github.com/go-chi/httprate v0.16.1` added to `go.mod`/`go.sum`.

### Item 5: Startup GEMINI_API_KEY format check ✅

**Fix:** `cmd/api/main.go` and `cmd/worker/main.go` — after `config.Load()`, log `WARN` (not fatal) if `cfg.GeminiAPIKey` doesn't start with `AIza`:

```
WARN: GEMINI_API_KEY does not look like a Google AI Studio key (expected prefix 'AIza') — vision extraction will likely fail silently
```

---

## PR3 — Fingerprint whitespace bug + rate-limit ordering verification

### Item 1: Trim fields before fingerprinting ✅

**Problem:** `Fingerprint()` joined fields with `\|` and collapsed whitespace via `strings.Fields`, but did not `TrimSpace` each field first. Padding adjacent to `\|` caused `strings.Fields` to split the pipe into its own token, producing a different hash for the same semantic job.

**Fix:** `internal/postings/model.go` — `TrimSpace` each field individually before joining:

```go
func Fingerprint(company, title, location string) string {
	key := strings.ToLower(strings.Join([]string{
		strings.TrimSpace(company),
		strings.TrimSpace(title),
		strings.TrimSpace(location),
	}, "|"))
	key = strings.Join(strings.Fields(key), " ")
	sum := sha256.Sum256([]byte(key))
	return hex.EncodeToString(sum[:])
}
```

**Test update:** `internal/postings/fingerprint_test.go` — padded row now produces the same hash as the normal row (`c4390a95...f2a5`), confirming the fix. All 5 rows verified against new format.

**Note:** No postings scraped at production scale yet, so this hash change costs nothing. If that changes before merge, a backfill migration is needed to avoid duplicate inserts.

### Item 2: Rate-limit middleware ordering ✅

**Ordering confirmed:** In `cmd/api/main.go`, `r.Use(authn.Middleware)` runs at group level before `r.With(userRateLimit(...))` at route level. In chi, group `Use` executes before route `With`, so the user ID is in context when httprate reads it. No reordering needed.

**Test:** `cmd/api/handlers_ratelimit_test.go` — `TestRateLimitKeyedByRealUserNotAnonymous`: two distinct authenticated users (1001, 1002). User A's limit exhausted (6th call → 429); user B's call in same test → 201. If ordering were wrong and both collapsed into `"anonymous"`, user B would incorrectly get 429 — this test catches that case where the PR2 tests would not.

**Temporary log output (evidence, since removed):**
```
rate-limit key: user:1001 (path=/submissions)  ×6
rate-limit key: user:1002 (path=/submissions)
```

No `"anonymous"` keys — proving per-user isolation works.

---

## All files changed

### New files
```
cmd/api/handlers_crud.go
cmd/api/handlers_repost.go
cmd/api/handlers_submissions.go
cmd/api/handlers_submissions_test.go
cmd/api/handlers_integration_test.go
cmd/api/handlers_ratelimit_test.go
cmd/api/helpers.go
internal/db/migrations/0004_submission_image_path.up.sql
internal/db/migrations/0005_submission_parsed_fields.up.sql
internal/phash/phash.go
internal/phash/phash_test.go
internal/submissions/model.go
internal/submissions/repository.go
internal/vision/gemini.go
internal/vision/gemini_test.go
internal/postings/fingerprint_test.go
docs/PR-crowd-submissions.md
docs/PR-fixes.md
```

### Modified files
```
cmd/api/main.go                          (wired repos + handlers + rate limiting + API key WARN)
cmd/api/handlers_submissions.go          (dedup-conflict merge fix from PR2)
cmd/api/handlers_ratelimit_test.go       (new two-real-user test from PR3; temp log removed)
internal/postings/model.go               (exported Fingerprint, TrimSpace fix from PR3)
internal/postings/repository.go          (MarkReposted, FindByID, FindByFingerprint, CrowdSubmissionSourceID)
internal/postings/fingerprint_test.go    (5 hardcoded vectors; updated padded-row hash)
internal/scrapers/jobberman/scraper.go   (reuses exported Fingerprint)
internal/auth/context.go                 (WithTestIdentity test helper)
go.mod / go.sum                          (goimagehash, google/uuid, go-chi/httprate)
.gitignore                               (uploads/)
.env.example                             (JWT_SECRET, GEMINI_API_KEY)
internal/alerts/alerts.go                (gofmt-only whitespace realignment, no logic change)
```

---

## Verification

```
go build ./...        → clean
go vet ./...          → clean
gofmt -l .            → clean
go test ./... -count=1 → all packages pass:

ok  github.com/SaiCanCode/scoutship/cmd/api
ok  github.com/SaiCanCode/scoutship/internal/phash
ok  github.com/SaiCanCode/scoutship/internal/postings
ok  github.com/SaiCanCode/scoutship/internal/vision
```

Integration tests were run against a live local Postgres instance (not mocked) and confirm:
- Double-approve returns 4xx
- Last-admin demote is refused; non-last admin demote succeeds
- Fingerprint-conflict merge returns existing posting ID with note
- Rate limit keys resolve to real user IDs, not `"anonymous"`

---

## PR4 — Magic-link authentication ✅

### New migration

| # | File | Change |
|---|------|--------|
| 0006 | `internal/db/migrations/0006_magic_links.up.sql` | Creates `magic_links` table (`id`, `email`, `token_hash`, `expires_at`, `used_at`, `created_at`) with indexes on `token_hash` and `email`. Only the SHA-256 hash of the token is stored — never the raw token. |

### New package: `internal/magiclink`

| File | Purpose |
|------|---------|
| `model.go` | `Link` struct (`ID`, `Email`, `TokenHash`, `ExpiresAt`, `UsedAt`, `CreatedAt`) |
| `token.go` | `GenerateToken()` (returns raw token + hash), `HashToken()` (SHA-256 hex) |
| `repository.go` | `Create(email, tokenHash, ttl)`, `FindValidByTokenHash(hash)` (unused + unexpired only, returns nil/nil if not found), `MarkUsed(id)` (`AND used_at IS NULL` guard against double-redeem race) |
| `sender.go` | `LinkSender` interface (`SendLink(ctx, email, link)`), `ConsoleSender` (logs link to stdout — development stopgap) |

### Auth changes

| File | Change |
|------|--------|
| `internal/auth/middleware.go` | Added `IssueToken(userID, role, canRepost, ttl)` — signs a JWT with the same `secret` field that `Middleware` verifies, so issued tokens are accepted by the auth middleware. |
| `internal/config/config.go` | Added `AppBaseURL string` (envconfig `APP_BASE_URL`, default `http://localhost:8080`) — used to build the verify link URL. |

### New endpoints

| Endpoint | Auth | Behaviour |
|----------|------|-----------|
| `POST /auth/request-link` | public (no auth) | Accepts `{"email": "..."}`. Validates email format (contains `@`). Generates token, stores hash, sends link via `LinkSender`. Always returns `200` with `{"message": "If that email is registered, a link has been sent."}` — never reveals whether an email exists. Rate limited to **3 req / 15 min per email** (keyed by email from request body, not IP — protects third parties from email bombs). |
| `GET /auth/verify?token=<rawToken>` | public (no auth) | Hashes token, finds valid unused unexpired link (401 if none), marks it used (401 if already used), finds or creates user by email (new users get default `'user'` role), issues 1-hour JWT. Returns `{"token": "<jwt>"}`. |

### Config

| File | Change |
|------|--------|
| `.env.example` | (Already documented `JWT_SECRET` and `GEMINI_API_KEY` from PR2.) |

### Tests

| Test | What it verifies |
|------|------------------|
| `TestRequestLinkAlwaysReturns200` | Non-existent email → 200 with generic message (no enumeration leak) |
| `TestVerifyValidTokenIssuesSession` | Full round trip: request link → extract token from `captureSender` test double → verify → valid JWT accepted by `authn.Middleware` |
| `TestVerifyExpiredTokenRejected` | Manually inserted expired row → 401 |
| `TestVerifyUsedTokenRejectedOnSecondAttempt` | Verify once → 200; same token again → 401 |
| `TestVerifyCreatesNewUserWithDefaultRole` | New email → user created with `role='user'` (not elevated) |

### Files changed

**New:** `internal/magiclink/` (model.go, token.go, repository.go, sender.go), `cmd/api/handlers_auth.go`, `cmd/api/handlers_auth_test.go`, migration `0006_magic_links.up.sql`

**Modified:** `cmd/api/main.go` (wired magiclink repo, ConsoleSender, auth routes), `internal/auth/middleware.go` (added `IssueToken`), `internal/config/config.go` (added `AppBaseURL`)

---

## PR5 — Fixed taxonomy for interests and posting matching ✅

### New package: `internal/taxonomy`

| File | Purpose |
|------|---------|
| `taxonomy.go` | Single source of truth for fixed vocabulary: `Fields` (software_engineering, mobile_development, data_ai, agriculture, oil_gas, finance, marketing, other), `OpportunityTypes` (internship, graduate_trainee, full_time, scholarship), `IsValidField()`, `IsValidOpportunityType()` |

### New migration

| # | File | Change |
|---|------|--------|
| 0007 | `internal/db/migrations/0007_taxonomy.up.sql` | Adds `interest_fields`/`interest_types` TEXT[] with CHECK constraints to `users`; adds nullable `field`/`opportunity_type` with CHECK constraints to `postings` |

### Supporting changes

| File | Change |
|------|--------|
| `internal/postings/model.go` | Added `Field *string` and `OpportunityType *string` to `Posting` struct (pointer for NULL support) |
| `internal/postings/repository.go` | Updated `Upsert`, `FindByID`, `FindByFingerprint` scans for new columns; added `ForInterests(ctx, fields, types, limit)` — broad OR match, degrades to general feed when both inputs empty |
| `internal/scrapers/jobberman/scraper.go` | Added `Category` field to `apifyListing`; added `mapJobbermanCategory()` — best-effort mapping from Jobberman categories to taxonomy fields, returns nil for unknown categories |
| `internal/vision/gemini.go` | Added `Field` and `OpportunityType` to `ExtractedFields`; updated prompt with exact allowed values; server-side validation in `parseResponse` — invalid values nulled out via `taxonomy.IsValidField`/`IsValidOpportunityType` |
| `cmd/api/handlers_submissions.go` | Approve endpoint accepts optional `field`/`opportunity_type` overrides in request body; reviewer override takes precedence over Gemini's extracted value; both validated against taxonomy |

### Tests

| Test | What it verifies |
|------|------------------|
| `TestIsValidField` / `TestIsValidOpportunityType` | All taxonomy values valid, invalid values rejected |
| `TestParseResponseNullsInvalidTaxonomyValues` | Gemini output with invalid field/opportunity_type → nulled out server-side |
| `TestParseResponseKeepsValidTaxonomyValues` | Valid taxonomy values pass through unchanged |
| `TestParseResponseFieldWhitespaceTrimmed` | Whitespace around valid values trimmed and validated |
| `TestMapJobbermanCategoryKnown` / `CaseInsensitive` / `UnknownReturnsNil` / `ReturnsTaxonomyValue` | Jobberman category mapping correctness |
| `TestForInterestsEmptyDegradesToGeneralFeed` | Empty fields/types → general feed, not empty list |
| `TestForInterestsMatchesField` / `MatchesType` / `BroadNotNarrow` | OR-match semantics (broad, not intersection) |
| `TestApproveWithTaxonomyOverride` | Reviewer override persists even when differing from Gemini's extraction |

### Files changed

**New:** `internal/taxonomy/` (taxonomy.go, taxonomy_test.go), `internal/vision/taxonomy_test.go`, `internal/scrapers/jobberman/scraper_test.go`, migration `0007_taxonomy.up.sql`

**Modified:** `internal/postings/model.go`, `internal/postings/repository.go`, `internal/scrapers/jobberman/scraper.go`, `internal/vision/gemini.go`, `cmd/api/handlers_submissions.go`, `cmd/api/handlers_integration_test.go`

---

## Remaining items (not code changes)

1. **Open a real GitHub PR** — `gh` CLI is not installed in this environment. Create a branch, commit, push, and open the PR via GitHub's web UI at:
   `https://github.com/SaiCanCode/scoutship/compare/main...<branch-name>?expand=1`

2. **Fix `GEMINI_API_KEY`** — the current `.env` value doesn't start with `AIza`. The startup WARN will fire until you swap in a real Google AI Studio key. Vision extraction will fail silently (graceful degradation) until then.

3. **Remove temporary log line** — already done (was in `userRateLimit` in `cmd/api/main.go`, removed as part of PR3 handoff).

---

**End of report.**
