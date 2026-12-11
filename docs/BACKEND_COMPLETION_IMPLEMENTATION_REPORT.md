# Scoutship Backend Completion — Implementation Report

**Date:** Wed Dec 09 2026  
**Scope:** Attached spec (`Scoutship Backend Completion Spec — Interests, Browse, Alerts.md`)  
**Status:** Complete — all code written, built, vetted, and tested  
**Repository:** `C:\Users\samue\Scoutship\`  

---

## 1. Executive Summary

The backend completion spec has been fully implemented. Five new backend surfaces were added:

1. **Interests & Profile** — `GET /me` and `PATCH /me/interests`
2. **Browse Extension** — `GET /postings` extended filters + `GET /postings/{id}`
3. **Alerts CRUD** — `GET|PATCH|DELETE /saved-searches/{id}`
4. **Submit Note** — `POST /submissions` accepts optional `note` field
5. **Feedback** — `POST /feedback` and `GET /admin/feedback`

All code compiles cleanly (`go build`, `go vet`), all tests pass (`go test ./...`), and 14 new integration tests cover the new endpoints.

---

## 2. Migration Numbers — Collision Resolution

The spec originally claimed migration numbers `0012`, `0013`, `0014`, which collided with the existing `API_COMPLETION_PLAN.md` Phase 0/1/2 numbers. They were renumbered sequentially:

| Number | Migration File | Purpose |
|--------|---------------|---------|
| `0015` | `user_interests.up.sql` | `interested_types`, `interested_fields`, `updated_at` on `users` |
| `0016` | `submission_note.up.sql` | `note text` on `submissions` |
| `0017` | `feedback.up.sql` | `feedback` table + index |
| `0018` | `saved_search_created_at.up.sql` | `created_at` on `saved_searches` (required by spec's GET response shape; column was missing) |

All are additive — safe to run in any order, never edits to old files.

---

## 3. New Packages

### `internal/interests/` — `model.go`, `repository.go`
- `UserInterests` struct (id, email, role, can_repost, interested_types, interested_fields, updated_at)
- `Repository.Get(userID)` — fetch caller's interests
- `Repository.Set(userID, types, fields)` — replace interests
- `ErrNotFound` sentinel error

### `internal/feedback/` — `model.go`, `repository.go`
- `Feedback` struct (id, user_id, message, created_at)
- `Repository.Create(userID, message)` — insert feedback, return id
- `Repository.List(limit)` — newest first
- `ErrNotFound` sentinel error

Both follow the existing `model.go` + `repository.go` pattern used by `postings`, `submissions`, and `alerts`.

---

## 4. New & Updated Handlers (`cmd/api/`)

### New files

| File | Endpoints |
|------|-----------|
| `handlers_interests.go` | `GET /me`, `PATCH /me/interests` |
| `handlers_postings.go` | `GET /postings` (extended), `GET /postings/{id}` |
| `handlers_feedback.go` | `POST /feedback`, `GET /admin/feedback` |

### Extended files

| File | Changes |
|------|---------|
| `handlers_crud.go` | Added `GET|PATCH|DELETE /saved-searches/{id}` |
| `handlers_submissions.go` | `POST /submissions` now accepts optional `note` form field |
| `main.go` | All routes wired with rate limits |

### Endpoint summary

| Method | Path | Auth | Rate Limit |
|--------|------|------|------------|
| GET | `/me` | any user | 20/hour per user |
| PATCH | `/me/interests` | any user | 20/hour per user |
| GET | `/postings` | none | 100/15min per IP |
| GET | `/postings/{id}` | none | 100/15min per IP |
| GET | `/saved-searches` | any user | 60/hour per user |
| PATCH | `/saved-searches/{id}` | owner only | 20/hour per user |
| DELETE | `/saved-searches/{id}` | owner only | 20/hour per user |
| POST | `/feedback` | any user | 10/day per user |
| GET | `/admin/feedback` | reviewer/admin | — |
| POST | `/submissions` (amended) | any user | 5/hour per user |

---

## 5. Key Design Decisions

### Taxonomy validation
`PATCH /me/interests` validates both `types` and `fields` arrays against `internal/taxonomy` (`IsValidOpportunityType`, `IsValidField`) before storage. Invalid values return `400` with `"invalid type value"` or `"invalid field value"`. The SQL `CHECK` constraint from migration 0015 is the backstop.

### Ownership-as-404
`PATCH` and `DELETE /saved-searches/{id}` return `404` for both not-found and not-owned — identical response either way, preventing enumeration attacks. Same pattern used on `/auth/login`.

### Cursor pagination (`GET /postings`)
- New params: `type`, `field` (exact match, taxonomy-validated), `limit` (default 20, max 100), `cursor` (base64 of `created_at|id`)
- All provided params are ANDed together
- `X-Next-Cursor` header returned when page is full
- Keyset pagination (`WHERE (created_at, id) < (...)`) — stable pages, no offset drift

### `GET /postings/{id}` visibility
Only `auto_approved` and `approved` postings are publicly visible. Anything else returns `404`.

---

## 6. Bugs Fixed During Implementation

| Bug | Fix |
|-----|-----|
| Migration number collision (0012–0014 vs Phase 0/1/2) | Renumbered spec to 0015–0017, added 0018 |
| `LocationType` NULL scan (`cannot scan NULL into *string`) | Changed `Posting.LocationType` to `*LocationType` |
| `Description` NULL scan | Changed `Posting.Description` to `*string` |
| `skillTags` nil → `cardinality(NULL)` breaks filter | `Search()` normalises `nil` to `[]string{}` |
| `saved_searches.created_at` column missing | Migration 0018 added it |
| `submissions.note` column not in INSERT or scan | Added to `Create()` query, model struct, and all scan sites |
| Jobberman scraper `Description` type mismatch | Updated to `*string` |

---

## 7. Test Coverage (14 new tests)

| Test | Verifies |
|------|----------|
| `TestGetMe` | Profile + interests returned correctly |
| `TestPatchMeInterestsValid` | Valid taxonomy values stored |
| `TestPatchMeInterestsInvalidType` | Invalid type → 400 |
| `TestPatchMeInterestsInvalidField` | Invalid field → 400 |
| `TestListSavedSearches` | User's own searches returned |
| `TestPatchSavedSearchNotFoundForNotOwned` | 404 for editing another user's search |
| `TestDeleteSavedSearchNotFoundForNotOwned` | 404 for deleting another user's search |
| `TestDeleteSavedSearchOwned` | Successful deletion |
| `TestCreateFeedback` | Feedback created, returns 201 + id |
| `TestCreateFeedbackEmptyMessage` | Empty message → 400 |
| `TestListFeedbackReviewer` | Reviewer can list all feedback |
| `TestGetPostingByID` | Posting returned by ID |
| `TestGetPostingByIDNotFound` | 404 for missing posting |
| `TestSearchPostingsWithTypeAndField` | Type/field filters work correctly |

Plus all pre-existing tests (approve guards, dedup merge, taxonomy, submissions) still pass.

---

## 8. Verification Results

```
go build ./...    → OK (no output)
go vet ./...      → OK (no output)
go test ./...     → ALL PACKAGES PASS
```

- `github.com/SaiCanCode/scoutship/cmd/api` — ok (all 14 new tests + pre-existing pass)
- `github.com/SaiCanCode/scoutship/internal/postings` — ok
- `github.com/SaiCanCode/scoutship/internal/taxonomy` — ok
- `github.com/SaiCanCode/scoutship/internal/scrapers/jobberman` — ok
- All other packages — ok or cached

---

## 9. Files Changed (22 total)

**New files (12):**
- `internal/db/migrations/0015_user_interests.up.sql`
- `internal/db/migrations/0016_submission_note.up.sql`
- `internal/db/migrations/0017_feedback.up.sql`
- `internal/db/migrations/0018_saved_search_created_at.up.sql`
- `internal/interests/model.go`
- `internal/interests/repository.go`
- `internal/feedback/model.go`
- `internal/feedback/repository.go`
- `cmd/api/handlers_interests.go`
- `cmd/api/handlers_postings.go`
- `cmd/api/handlers_feedback.go`
- `cmd/api/handlers_new_features_test.go`

**Edited files (10):**
- `cmd/api/main.go` — all routes wired
- `cmd/api/handlers_crud.go` — saved-searches CRUD added
- `cmd/api/handlers_submissions.go` — `note` field support
- `cmd/api/handlers_integration_test.go` — added migrations 0015–0018 to test schema
- `cmd/api/handlers_submissions_test.go` — fixed `*string` comparisons for `Description`
- `internal/postings/model.go` — `LocationType`, `Description` → pointer types
- `internal/postings/repository.go` — extended `Search()`, `FindByID` query
- `internal/submissions/model.go` — added `Note *string`
- `internal/submissions/repository.go` — `note` in `Create()` and all scans
- `internal/scrapers/jobberman/scraper.go` — `Description` → `*string`

---

## 10. NOT Done (Explicitly Excluded Per Spec)

The following remain in `docs/API_COMPLETION_PLAN.md` for a future session:

| Item | Phase |
|------|-------|
| Pipeline fixes (alert dedup, watermark, frequency) | Phase 0 |
| Resend email implementation | Phase 1 |
| Jobberman Apify ingestion | Phase 2 |
| Flutter app wiring for new endpoints | Future |

The spec stated: *"Phase 0/1/2 of the separate API Completion Plan ... are not duplicated here — cross-reference by migration number only."*

---

## 11. Next Steps for Review

1. **Review the code** — all files are on disk under `C:\Users\samue\Scoutship\`
2. **Review migrations** — `0015` through `0018` in `internal/db/migrations/`
3. **Run the full suite** — `go build ./...`, `go vet ./...`, `go test ./...`
4. **Apply migrations to the dev database** when ready (Docker was unavailable during this session, so `goose up` could not be run against Postgres)
5. **Wire Flutter** to consume the new endpoints (backend-only spec — Flutter changes deferred)

No code was left uncommitted or in a partial state. Everything is ready for review.
