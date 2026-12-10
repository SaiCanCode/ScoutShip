# Scoutship — Pipeline Review Document

**Date:** Wed Dec 09 2026  
**Status:** ✅ Implementation complete and verified  
**Repository:** `C:\Users\samue\Scoutship\`

---

## 1. What Was Just Completed

The attached spec (`Scoutship Backend Completion Spec — Interests, Browse, Alerts.md`) has been fully implemented against the live database. Five new backend surfaces were added:

| Surface | Endpoints | Auth | Rate Limit |
|---------|-----------|------|------------|
| **Interests & Profile** | `GET /me` · `PATCH /me/interests` | any user | 20/hour per user |
| **Browse Extension** | `GET /postings` (type/field/limit/cursor) · `GET /postings/{id}` | none | 100/15min per IP |
| **Alerts CRUD** | `GET /saved-searches` · `PATCH|DELETE /saved-searches/{id}` | owner only | 60/20/20 per hour per user |
| **Submit Note** | `POST /submissions` accepts optional `note` field | any user | 5/hour per user |
| **Feedback** | `POST /feedback` · `GET /admin/feedback` | any user / reviewer+admin | 10/day per user |

### Migrations Applied to Live DB

| Migration | File | Status |
|-----------|------|--------|
| `0015` | `user_interests.up.sql` | ✅ Applied |
| `0016` | `submission_note.up.sql` | ✅ Applied |
| `0017` | `feedback.up.sql` | ✅ Applied |
| `0018` | `saved_search_created_at.up.sql` | ✅ Applied |

Migration 0018 was added during implementation (not in the original spec) because `saved_searches.created_at` was missing but required by the spec's GET response shape. It uses `DEFAULT now()` so existing rows are not left with NULL.

### New Code Packages

- `internal/interests/` — `model.go`, `repository.go` (read/write user interests)
- `internal/feedback/` — `model.go`, `repository.go` (create/list feedback)

### Files Created (12)
- 4 migration files
- `internal/interests/{model,repository}.go`
- `internal/feedback/{model,repository}.go`
- `cmd/api/handlers_interests.go`
- `cmd/api/handlers_postings.go`
- `cmd/api/handlers_feedback.go`
- `cmd/api/handlers_new_features_test.go` (14 new tests)

### Files Edited (10)
- `cmd/api/main.go` — all routes wired
- `cmd/api/handlers_crud.go` — saved-searches CRUD added
- `cmd/api/handlers_submissions.go` — `note` field support
- `cmd/api/handlers_integration_test.go` — added migrations 0015–0018 to test schema
- `cmd/api/handlers_submissions_test.go` — fixed `*string` comparisons for `Description`
- `internal/postings/{model,repository}.go` — extended `Search()`, `FindByID` query; `LocationType`/`Description` → pointer types
- `internal/submissions/{model,repository}.go` — `note` in `Create()` and all scans
- `internal/scrapers/jobberman/scraper.go` — `Description` → `*string`

---

## 2. Bugs Fixed During Implementation

| Bug | Root Cause | Fix |
|-----|-----------|-----|
| Migration number collision (spec used 0012–0014, Phase 0/1/2 also used them) | Duplicate migration numbers would corrupt state | Renumbered spec to 0015–0017, added 0018 |
| `LocationType` NULL scan (`cannot scan NULL into *string`) | Column is nullable; Go model used non-pointer string | Changed `Posting.LocationType` to `*LocationType` |
| `Description` NULL scan | Column is nullable; Go model used non-pointer string | Changed `Posting.Description` to `*string` |
| `skillTags` nil → `cardinality(NULL)` breaks filter | pgx sends NULL for nil slice; SQL `cardinality(NULL) = 0` is false | `Search()` normalises `nil` to `[]string{}` |
| `saved_searches.created_at` column missing | Table didn't have it; spec's GET response requires it | Migration 0018 added it with `DEFAULT now()` |
| `submissions.note` column not in INSERT or scans | New column not wired through the repository | Added to `Create()` query, model struct, and all scan sites |
| Jobberman scraper `Description` type mismatch | `item.Description` is `string`; model now expects `*string` | Changed to `&item.Description` |

---

## 3. Verification Results

### Automated Checks

```
go build ./...    → OK
go vet ./...      → OK
go test ./...     → ALL PACKAGES PASS
```

14 new integration tests all pass:
- `TestGetMe`, `TestPatchMeInterestsValid/InvalidType/InvalidField`
- `TestListSavedSearches`, `TestPatchSavedSearchNotFoundForNotOwned`
- `TestDeleteSavedSearchNotFoundForNotOwned`, `TestDeleteSavedSearchOwned`
- `TestCreateFeedback`, `TestCreateFeedbackEmptyMessage`
- `TestListFeedbackReviewer`
- `TestGetPostingByID`, `TestGetPostingByIDNotFound`
- `TestSearchPostingsWithTypeAndField`

### Manual Checks (against real database + running API)

| Step | Check | Result |
|------|-------|--------|
| Docker/Postgres | Container reachable | ✅ |
| Migrations via goose | 0015–0018 applied | ✅ |
| SQL CHECK constraint | Invalid `interested_types` rejected at DB level | ✅ |
| `GET /me` | Returns user with empty interests | ✅ |
| `PATCH /me/interests` valid | Returns 200 + stored interests | ✅ |
| `PATCH /me/interests` invalid | Returns 400 `invalid type value` | ✅ |
| `GET /postings` with filters | Returns 200 + rate-limit headers | ✅ |
| `GET /saved-searches` | Returns `[]` for new user | ✅ |
| `POST /feedback` | Returns 201 + `{"id":1}` | ✅ |
| `postings.review_status` column | EXISTS with correct CHECK constraint | ✅ |
| Migration 0018 `created_at` | `DEFAULT now()` on live table | ✅ |
| `users.updated_at` | Written by `Repository.Set()` | ✅ |

### Schema Confirmed on Live Database

| Table | Column | Type | Default |
|-------|--------|------|---------|
| `users` | `interested_types` | text[] | `{}` |
| `users` | `interested_fields` | text[] | `{}` |
| `users` | `updated_at` | timestamptz | `now()` |
| `saved_searches` | `created_at` | timestamptz | `now()` |
| `submissions` | `note` | text | NULL |
| `feedback` | full table | — | PK + FK |

---

## 4. What Is NOT Done (Explicitly Out of Scope for This Spec)

The spec explicitly excludes Phase 0/1/2 of the separate `API_COMPLETION_PLAN.md`. These remain for a future session:

| Item | Phase | What It Is |
|------|-------|------------|
| **Pipeline fixes** | Phase 0 | Alert dedup unique index, `last_alerted_at` watermark, `frequency` honored, scraper `normalize()` fixes (deadline/posted_at/location_type), Apify status check + longer timeout |
| **Resend email** | Phase 1 | Real mail API, templates, unsubscribe, retry/dedupe |
| **Jobberman ingestion** | Phase 2 | Apify actor credentials, `internal/ingest` service, `POST /admin/scrape` trigger |
| **Flutter wiring** | Future | Frontend consumption of new endpoints |

Also noted as a gap: `POST /auth/login` currently has **no rate limit**. Before enabling production mail (Phase 1), add `httprate.LimitByIP(5, 15*time.Minute)` on `/auth/login` to prevent email-bomb abuse.

---

## 5. What's Next — Recommended Order

Based on the `API_COMPLETION_PLAN.md`, the pipeline continues:

### Phase 0 — Fix the Pipeline (first, before adding email)
1. Stop alerts being marked `sent_at` without actually sending
2. Add `UNIQUE(saved_search_id, posting_id)` to `pending_alerts` (prevents duplicate alert rows)
3. Write `last_alerted_at` from a job-start watermark (advances the matching window)
4. Add `last_digest_at` to `saved_searches` and honor `frequency` (daily/weekly)
5. Populate `deadline`, `posted_at`, `location_type`, `opportunity_type` in `normalize()`
6. Harden Apify call (status check, 120s timeout, body cap, retry)
7. Apply `deadline_window_days` filter in `EnqueueMatches`

### Phase 1 — Mail API (Resend)
1. `internal/mail` package with `Sender` interface + `ResendSender` + `LogSender`
2. Config: `MAIL_PROVIDER`, `MAIL_API_KEY`, `MAIL_FROM_ADDRESS`, `MAIL_FROM_NAME`
3. HTML + text digest templates with unsubscribe link
4. One email per saved search per frequency window
5. `GET /unsubscribe?token=` endpoint + `List-Unsubscribe` headers
6. Rate limit `POST /auth/login` before enabling production mail
7. Idempotency keys, retry with backoff, mark `sent_at` only on 2xx

### Phase 2 — Jobberman Ingestion
1. `APIFY_TOKEN` + `JOBBERMAN_ACTOR_URL` credentials + fail-fast validation
2. `internal/ingest.Run()` shared service (fetch → normalize → upsert → enqueue matches)
3. `POST /admin/scrape` manual trigger endpoint
4. Cron scheduling (configurable expression)
5. Verify against real actor output, adjust `normalize()` mappings

### Phase 3 — Missing Read Endpoints
1. `GET /admin/submissions/{id}/image` with path-traversal guard
2. `GET/PATCH/DELETE /saved-searches/{id}` (already done in this spec)
3. `GET /postings/{id}` (already done in this spec)
4. `GET /me` / `PATCH /me/interests` (already done in this spec)
5. `POST /feedback` / `GET /admin/feedback` (already done in this spec)
6. Flutter wiring for all new endpoints

---

## 6. Files You Should Review Before Moving On

| File | Why Review |
|------|------------|
| `docs/BACKEND_COMPLETION_IMPLEMENTATION_REPORT.md` | Full implementation detail (this document's source) |
| `docs/API_COMPLETION_PLAN.md` | The Phase 0/1/2 plan — what comes next |
| `docs\endpoints-consumption.md` | Updated endpoint consumption doc |
| `Learninng.md` | Updated Flutter connection guide |
| `internal/db/migrations/0015–0018.up.sql` | The four migrations — verify they match your intent |
| `cmd/api/main.go` | All routes wired — check nothing unexpected |
| `cmd/api/handlers_new_features_test.go` | 14 new tests — read them to confirm behavior |

---

## 7. Bottom Line

✅ **Everything from the attached spec is implemented, migrated, tested, and verified against the live database.**  
✅ **No partial work remains.**  
✅ **All checks pass:** build, vet, test, manual curl verification against the running API.

The system is in a clean, shippable state for this scope. When you're ready, move to **Phase 0** (pipeline fixes) in `docs/API_COMPLETION_PLAN.md` — that's the blocking dependency before email and ingestion can go live.
