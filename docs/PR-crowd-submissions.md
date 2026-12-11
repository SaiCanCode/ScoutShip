# PR: Crowd-submission pipeline, review endpoints, and remaining CRUD stubs

**Status:** Ready for review
**Scope:** Backend only (`cmd/api`, `internal/*`, DB migrations). No frontend changes.

---

## Summary

Implements every stub endpoint in `cmd/api/main.go` against the handler spec
(`HANDLER_SPECS.md`), plus the schema and support packages the spec required:

- **Crowd submissions** — users submit an opportunity as text, a screenshot, or
  both. Screenshots are perceptually-hashed to catch near-duplicate uploads
  *before* any Gemini API spend, stored on disk, and passed to Gemini vision
  for structured extraction. Gemini failing never blocks a submission.
- **Review queue** — reviewers/admins list pending submissions, then approve
  (which creates the live `postings` row) or reject them.
- **Repost** — users with the `can_repost` flag can bump a posting.
- **CRUD trio** — saved searches, admin sources, admin user role changes.

## Migrations

| # | File | What it does |
|---|------|--------------|
| 0004 | `0004_submission_image_path.up.sql` | Adds nullable `submissions.image_path` — the stored screenshot path. Null for text-only submissions. |
| 0005 | `0005_submission_parsed_fields.up.sql` | Adds nullable `submissions.parsed_fields` (JSONB) — the frozen Gemini extraction, captured at submit time so approval builds the posting from exactly what the reviewer saw. |

Run migrations before deploying this code. Both columns are nullable, so the
migration is safe on a table with existing rows.

## New packages

| Package | Purpose |
|---------|---------|
| `internal/phash` | Perceptual hashing (`goimagehash.PerceptionHash`) + Hamming-distance compare. Returns bare 16-char hex (not the library's `"p:…"`-prefixed format). Registers jpeg/png/gif decoders — the library doesn't do it itself. |
| `internal/vision` | Gemini `generateContent` client. Plain `http.Client`, no SDK. Strict JSON prompt, `responseMimeType: application/json`, temperature 0. Non-JSON / blocked / errored responses become errors — never a crash, never fabricated fields. |
| `internal/submissions` | Model + `Repository`, mirroring `internal/postings` structure. |

## Endpoints

| Endpoint | Auth | Behaviour |
|----------|------|-----------|
| `POST /submissions` | any logged-in user | multipart `text` and/or `image` (≥1 required). Order matters: phash → near-dup check (409 `{"duplicate_of": id}`, **before** Gemini) → save image to `./uploads/submissions/<uuid>.jpg` → Gemini extract → insert. Gemini failure logs and continues with empty parsed fields. |
| `GET /admin/submissions` | reviewer/admin | Pending queue, oldest first. `?limit=` 1–500, default 100. Includes `image_path` and `parsed_fields`. |
| `POST /admin/submissions/{id}/approve` | reviewer/admin | Status-guarded approve (`AND status='pending_review'`), then creates the postings row from frozen parsed fields. Returns `{"posting_id": n}`. |
| `POST /admin/submissions/{id}/reject` | reviewer/admin | Status-guarded reject. Returns `{"status": "rejected"}`. |
| `POST /postings/{id}/repost` | `can_repost` flag | Stamps `reposted_by`/`reposted_at`. Refuses rejected postings (would leak them back into circulation). |
| `POST /saved-searches` | any logged-in user | Validates frequency/window days, inserts against `saved_searches`. |
| `POST /admin/sources` | admin | Validates `source_type` against the CHECK constraint. |
| `PATCH /admin/users/{id}/role` | admin | Role + optional `can_repost`. Guards against demoting the last admin. |

## Design decisions worth knowing about

1. **Parsed fields are persisted, not re-extracted.** The spec's approve step
   said "build a posting from the submission's parsed fields" but the schema
   had nowhere to keep them. Storing them at submit time (migration 0005) means
   no second Gemini call at approve time and zero drift between what the
   reviewer saw and what gets published.
2. **`Fingerprint()` moved from `internal/scrapers/jobberman` to
   `internal/postings`** (exported). Approval must build a `postings` row and
   `fingerprint` is NOT NULL + UNIQUE — one canonical implementation now, and
   crowd submissions dedupe against scraped ones. Output is byte-identical to
   the old unexported version; existing fingerprints are unaffected.
3. **`CrowdSubmissionSourceID`** resolves (and on a fresh database, self-seeds)
   the `crowd_submission` sources row, so approve works without a manual seed.
4. **Duplicate check fails closed.** If the near-duplicate lookup errors, the
   submission is rejected with a 500 rather than bypassing the check.
5. **Undecodable images are rejected**, not stored un-hashed — otherwise they
   would bypass dedup permanently.
6. **Image-only submissions get a `raw_text` placeholder** if Gemini fails
   (`submissions.raw_text` is NOT NULL, migration 0001) — the submission still
   reaches the review queue instead of erroring.
7. **`duplicate_of` points at the earliest submission** (candidates scanned in
   `id ASC` order).

## Tests

`go build ./...`, `go vet ./...`, `gofmt -l .` all clean.

| Package | Coverage |
|---------|----------|
| `internal/phash` | Determinism, hex format, identical/1-bit/64-bit distances, invalid input, symmetry |
| `internal/vision` | Response parsing: valid, whitespace/empty-tag normalization, markdown fences, prose output, blocked, API errors, no candidates, multi-part text concatenation |
| `cmd/api` | `submissionToPosting`: parsed-fields path, text-only fallback, unparseable deadline → nil, no title → refuse, corrupt JSON → degrade, round-trip no-drift check |

No integration tests against a live Postgres yet — repository SQL is
straightforward but unverified by CI. Follow-up recommended.

## Ops / config notes

- **`GEMINI_API_KEY` must be a real Google AI Studio key** (shape `AIza…`).
  The current `.env` value doesn't look like one — submissions will still work
  (graceful degradation is by design), but parsed fields will be empty until
  it's fixed.
- `.env.example` now documents `JWT_SECRET` and `GEMINI_API_KEY`.
- `uploads/` is gitignored (user data).
- Config gain: nothing new required — `GEMINI_API_KEY` was already in
  `config.Load()`.

## Files changed

**New:** `internal/phash/`, `internal/vision/`, `internal/submissions/`,
`cmd/api/handlers_{submissions,repost,crud}.go`, `cmd/api/helpers.go`,
migrations 0004 + 0005, tests for phash/vision/submission-conversion.

**Modified:** `cmd/api/main.go` (wire repos + real handlers),
`internal/postings/{model,repository}.go` (Fingerprint, MarkReposted,
FindByID, FindByFingerprint, CrowdSubmissionSourceID),
`internal/scrapers/jobberman/scraper.go` (reuse exported Fingerprint),
`go.mod`/`go.sum` (`goimagehash`, `google/uuid`), `.gitignore`, `.env.example`.

**Incidental:** `internal/alerts/alerts.go` — gofmt-only whitespace realignment
of `DueAlert` (pre-existing drift), no logic change.
