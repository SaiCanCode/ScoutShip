# PR: Fix dedup-conflict handling, verify fingerprint correctness, add rate limiting, add config validation

**Scope:** Fixes four gaps identified in review of the crowd-submission PR.
Each item below is implemented with a passing test.

---

## Item 1: Fix dedup-conflict handling on approve

**Problem:** `postings.Upsert` does `ON CONFLICT (fingerprint) DO NOTHING
RETURNING id`. When a crowd submission's fingerprint collides with an
existing posting (e.g. a scraper already pulled the same job), no row is
returned and `Scan(&id)` fails with `pgx.ErrNoRows`, producing a 500
instead of merging.

**Fix:**
- Confirmed `FindByFingerprint(ctx, fingerprint)` already exists in
  `internal/postings/repository.go` and is wired into the approve path
  via `createPostingFromSubmission`.
- `createPostingFromSubmission` now calls `Upsert` first. On
  `pgx.ErrNoRows` (fingerprint conflict), it calls `FindByFingerprint`
  to get the existing posting's ID, marks the submission `approved` with
  `parsed_posting_id` pointing at the existing posting, and returns
  `{"posting_id": <existing id>, "note": "merged with existing posting"}`
  instead of a 500.

**Test:** `TestApproveMergesWithExistingPosting` (integration, live
Postgres) — seeds a posting, creates a crowd submission whose parsed
fields produce the same fingerprint, approves it, and asserts the
response points at the existing posting with the merge note.

**Files:** `cmd/api/handlers_submissions.go`

---

## Item 2: Verify Fingerprint() is byte-identical to the old version

**Problem:** The prior PR claimed `postings.Fingerprint()` was byte-
identical to the old unexported scraper version without demonstrating it.

**Fix:**
- Added `internal/postings/fingerprint_test.go` with 5 fixed input
  triples covering: normal input, mixed case (ToLower normalization),
  extra whitespace (strings.Fields collapse), empty location, and
  unicode in company name.
- Expected hashes computed by running the original scraper-internal
  fingerprint logic side by side with the new exported version and
  hardcoded. Any drift in `postings.Fingerprint()` will fail this test.

**Test vectors:**
| company | title | location | expected hash |
|---------|-------|----------|---------------|
| Google | Software Engineer | Mountain View | c4390a95...6f2a5 |
| GOOGLE | SOFTWARE ENGINEER | MOUNTAIN VIEW | c4390a95...6f2a5 |
| "  Google  " | "  Software  Engineer  " | "  Mountain  View  " | 3ea21f00...5a3ba |
| Google | Software Engineer | "" | 4d6b4af1...eb10326 |
| München Tech | Software Engineer | München | bb52fe75...dd2223e |

**Files:** `internal/postings/fingerprint_test.go`

---

## Item 3: Integration tests for security-relevant SQL guards

**Problem:** Zero integration tests existed for the two DB-level guards.
Unit tests on request parsing don't exercise actual constraint
behavior.

**Fix:** Added integration tests against a real throwaway Postgres
(`scoutship_test` database, dropped and recreated each run, all 5
migrations applied):

**Test A — `TestApproveTwiceReturns4xx`:** Approves the same submission
ID twice. Asserts the first succeeds (200) and the second returns 4xx
(because the `WHERE status='pending_review'` guard no longer matches) —
not a 200, not a 500.

**Test B — `TestDemoteLastAdminRefused`:** Creates a user with role
`admin` as the only admin in the test DB. Attempts `PATCH
/admin/users/{id}/role` to demote them to `user` — asserts 4xx refusal.
Then creates a second admin and retries — asserts 200 success.

**Test C — `TestApproveMergesWithExistingPosting`:** (from Item 1)
Seeds a posting, submits a crowd submission with matching fingerprint,
approves, asserts response points at existing posting.

**Files:** `cmd/api/handlers_integration_test.go`, `internal/auth/context.go`
(added `WithTestIdentity` test helper)

---

## Item 4: Rate limiting middleware

**Problem:** Rate limiting was planned but never implemented — a gap,
not new scope.

**Fix:** Added `go-chi/httprate` middleware in `cmd/api/main.go`:

| Endpoint | Limit | Window | Key |
|----------|-------|--------|-----|
| `/postings` (public, read) | 100 req | 15 min | IP |
| `/submissions` (spam vector — image + paid Gemini) | 5 req | 1 hour | authenticated user ID |
| `/saved-searches` | 20 req | 1 hour | authenticated user ID |

Per-user limits are keyed by `auth.UserIDFromContext` (not IP), so users
on shared/mobile IPs aren't penalized for each other, and IP rotation
can't bypass the limit. Requests without a valid user ID fall back to
the key `"anonymous"`.

Applied as `r.With(...)` middleware in the relevant `r.Group` blocks —
not inside individual handlers.

**Tests:**
- `TestSubmissionRateLimit` — 6th `/submissions` call within an hour
  from the same user returns 429, not 201.
- `TestSubmissionRateLimitPerUser` — a different user is unaffected by
  another user's exhausted limit.

**Files:** `cmd/api/main.go`, `cmd/api/handlers_ratelimit_test.go`,
`go.mod`/`go.sum` (added `github.com/go-chi/httprate v0.16.1`)

---

## Item 5: Startup sanity check on GEMINI_API_KEY format

**Problem:** A malformed Gemini API key fails silently inside Gemini
calls with no indication at startup — discovered only downstream.

**Fix:** After `config.Load()` in both `cmd/api/main.go` and
`cmd/worker/main.go`, log a `WARN` (not fatal) if
`cfg.GeminiAPIKey` doesn't start with `AIza`:

```
WARN: GEMINI_API_KEY does not look like a Google AI Studio key
(expected prefix 'AIza') — vision extraction will likely fail silently
```

This surfaces the misconfiguration immediately in logs instead of at
runtime.

**Files:** `cmd/api/main.go`, `cmd/worker/main.go`

---

## Acceptance

All items have passing tests:

```
ok  	github.com/SaiCanCode/scoutship/cmd/api		(includes integration tests against live Postgres)
ok  	github.com/SaiCanCode/scoutship/internal/phash
ok  	github.com/SaiCanCode/scoutship/internal/postings	(includes fingerprint drift test)
ok  	github.com/SaiCanCode/scoutship/internal/vision
```

`go build ./...`, `go vet ./...`, `gofmt -l .` all clean.

For Items 1 and 3, the integration tests were run against a local
Postgres instance (not mocked) and confirm:
- Double-approve returns 4xx (not 200/500)
- Last-admin demote is refused; non-last admin demote succeeds
- Fingerprint-conflict merge returns the existing posting ID with a
  note

---

# PR3: Fix fingerprint whitespace bug, verify rate-limit middleware ordering

**Scope:** Two items surfaced during review of PR2. Both implemented with
passing tests.

---

## Item 1: Trim fields before fingerprinting ✅

**Problem:** `Fingerprint()` joined company/title/location with `\|` and
collapsed whitespace via `strings.Fields`, but did NOT trim each field
individually first. Leading/trailing whitespace adjacent to the `\|`
separator caused `strings.Fields` to split the pipe into its own token,
producing a different fingerprint for the same semantic job.

**Fix:** `internal/postings/model.go` — `TrimSpace` each field
individually before joining:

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

**Test update:** `internal/postings/fingerprint_test.go` — the "padded"
row (`"  Google  ", "  Software  Engineer  ", "  Mountain  View  "`)
now produces the same hash as the "normal" row
(`c4390a95d4f9f407e8d6881dbfb58514d0391132f4f2e5e9fed694568756f2a5`),
confirming the bug is fixed. All 5 rows verified against the new format.

**Note:** No postings scraped at production scale yet, so this hash change
costs nothing. If that changes before merge, a backfill migration would be
needed to avoid duplicate inserts.

---

## Item 2: Prove rate-limit middleware ordering ✅

**Ordering confirmation:** In `cmd/api/main.go`, the authenticated group
applies `r.Use(authn.Middleware)` at the group level, then
`r.With(userRateLimit(...))` at the route level. In chi, group `Use`
middleware runs before route `With` middleware, so authn correctly runs
before httprate — the user ID is in context when the rate-limit key
function reads it. No reordering was needed.

**Test:** `cmd/api/handlers_ratelimit_test.go` — added
`TestRateLimitKeyedByRealUserNotAnonymous`: two distinct authenticated
users (1001 and 1002). User A's limit (5/hr) is exhausted, the 6th call
as user A returns 429, and a call as user B in the same test returns 201.
If middleware ordering were wrong and both users collapsed into the
`"anonymous"` bucket, user B would incorrectly get 429.

**Temporary logging added** to `userRateLimit` key function (to be removed
after merge):

```
2026/12/05 10:49:02 rate-limit key: user:1001 (path=/submissions)
2026/12/05 10:49:02 rate-limit key: user:1001 (path=/submissions)
2026/12/05 10:49:02 rate-limit key: user:1001 (path=/submissions)
2026/12/05 10:49:02 rate-limit key: user:1001 (path=/submissions)
2026/12/05 10:49:02 rate-limit key: user:1001 (path=/submissions)
2026/12/05 10:49:02 rate-limit key: user:1001 (path=/submissions)
2026/12/05 10:49:02 rate-limit key: user:1002 (path=/submissions)
```

This log output confirms per-user keys resolve correctly — `user:1001`
and `user:1002`, never `"anonymous"` — proving the middleware ordering is
correct.

**Files changed:**
- `internal/postings/model.go` — TrimSpace before fingerprinting
- `internal/postings/fingerprint_test.go` — updated expected hash for padded row
- `cmd/api/main.go` — temporary log line in rate-limit key function
- `cmd/api/handlers_ratelimit_test.go` — new two-real-user test

---

**All PR2 + PR3 tests pass:**
```
ok  	github.com/SaiCanCode/scoutship/cmd/api
ok  	github.com/SaiCanCode/scoutship/internal/phash
ok  	github.com/SaiCanCode/scoutship/internal/postings
ok  	github.com/SaiCanCode/scoutship/internal/vision
```

`go build ./...`, `go vet ./...`, `gofmt -l .` all clean.
