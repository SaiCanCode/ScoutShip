# Backend Status Update — Completion Spec & Pipeline

**Date:** Thu Dec 10 2026
**Scope:** Status of `Scoutship Backend Completion Spec — Interests, Browse, Alerts.md` (✅ complete), plus what remains from `docs/API_COMPLETION_PLAN.md` (Phases 0–2).

---

## 1. One-line summary

The **Backend Completion Spec is fully implemented, migrated, and tested** (migrations `0015–0018`). What remains is the **pipeline work** from the separate API Completion Plan: Phase 0 (alert-dedup fixes), Phase 1 (Resend email), Phase 2 (Jobberman ingestion) — none of which has been started.

---

## 2. What has been done

### Backend Completion Spec — ✅ COMPLETE

| Surface | Endpoints | Migration | Status |
|---|---|---|---|
| Interests & profile | `GET /me`, `PATCH /me/interests` | `0015_user_interests` | ✅ Done |
| Browse extension | `GET /postings` (type/field/limit/cursor), `GET /postings/{id}` | none needed | ✅ Done |
| Alerts CRUD | `GET /saved-searches`, `PATCH /saved-searches/{id}`, `DELETE /saved-searches/{id}` | `0018_saved_search_created_at` | ✅ Done |
| Submit note | `POST /submissions` accepts `note` | `0016_submission_note` | ✅ Done |
| Feedback | `POST /feedback`, `GET /admin/feedback` | `0017_feedback` | ✅ Done |

Supporting work completed alongside the spec:
- New packages: `internal/interests`, `internal/feedback`
- Handlers: `handlers_interests.go`, `handlers_postings.go`, `handlers_feedback.go`; CRUD extended in `handlers_crud.go`
- Taxonomy validation (Go-level `IsValidField` / `IsValidOpportunityType` + SQL CHECK constraints)
- Ownership-as-404 on all id-scoped user routes
- Keyset cursor pagination (`base64(created_at|id)`, `X-Next-Cursor` header)
- Rate limits per spec (interests 20/h, saved-searches 60/20/20 per h, feedback 10/day, postings 100/15min per IP)
- 14 new integration tests, all passing; `go build` / `go vet` / `go test` green
- Bugs fixed during implementation: `LocationType`/`Description` NULL-scan (pointer types), `skillTags` nil → `cardinality(NULL)` filter bug, `FindByID` missing taxonomy columns

### Flutter consumption — ✅ COMPLETE

All spec endpoints are wired in the app: Login (email-only + format validation), Interests onboarding, Browse (filters + cursor pagination), Submit (+ note field), Alerts (list/edit/delete), Feedback (as 4th tab). Responsive layouts: sidebar on desktop, bottom nav on mobile; two-column desktop layouts for Submit and Alerts that fit on screen without scrolling. `flutter analyze` clean, `flutter test` 4/4.

---

## 3. What is pending — NOT worked on

Everything below is from `docs/API_COMPLETION_PLAN.md`. **None of it has been started.**

### Phase 0 — Pipeline fixes (do first)

| Item | Detail |
|---|---|
| Mark-sent-on-success | Worker currently marks `pending_alerts.sent_at` without sending anything — alerts are permanently lost |
| Alert dedup | `pending_alerts` has **no unique constraint** → duplicate rows on every scrape cycle |
| Watermark | `last_alerted_at` is read by `EnqueueMatches` but never written → window never advances |
| Frequency | `saved_searches.frequency` stored but ignored → dispatch every 30 min regardless |
| Scraper normalize | Drops `deadline`, `postedDate`, `location_type`, `opportunity_type`, `skill_tags`; stores raw HTML descriptions |
| Apify hardening | No status-code check, 30s timeout (too short), no retry |
| Deadline filter | `saved_searches.deadline_window_days` never applied in matching |
| Login rate limit | `POST /auth/login` unlimited — must land before production mail |

### Phase 1 — Mail (Resend)

`internal/mail` package (Sender interface, ResendSender, LogSender), digest templates, unsubscribe endpoint + `List-Unsubscribe` headers, digest grouping per saved search, idempotency keys, retry/backoff. Prerequisite: verified sending domain.

### Phase 2 — Jobberman ingestion

`APIFY_TOKEN` + `JOBBERMAN_ACTOR_URL` (both empty in `.env`), `internal/ingest.Run()` shared service, `POST /admin/scrape` manual trigger, verify normalize() against real actor output. **Zero postings exist in the database** — nothing has ever been ingested.

### Phase 3 leftovers

`GET /admin/submissions/{id}/image` (screenshot serving with traversal guard), `GET /admin/sources`, Flutter posting-detail screen.

---

## 4. Migration status

### Applied to the live database

| # | Migration | Applied |
|---|---|---|
| 0001–0011 | Core schema through email-only auth | ✅ |
| 0015 | `user_interests` — interested_types/fields + CHECKs + updated_at | ✅ Dec 9 |
| 0016 | `submission_note` — note column | ✅ Dec 9 |
| 0017 | `feedback` — table + index | ✅ Dec 9 |
| 0018 | `saved_search_created_at` — created_at DEFAULT now() | ✅ Dec 9 |

### ⚠️ Renumbering rule — read before adding migrations

The numbers **`0012`, `0013`, `0014` are skipped and must not be used** — they were originally claimed by both the completion spec and the Phase 0/1/2 plan (collision, resolved by renumbering the spec to 0015–0017). **Goose will not backfill lower-numbered migrations after higher ones have run** — it only applies versions greater than the current version (currently **18**).

Therefore:

| Pending work | Migration number to use | Contents |
|---|---|---|
| **Phase 0** | **`0019_pending_alerts_dedup`** | Unique index `(saved_search_id, posting_id)`, `send_attempts INT`, `last_error TEXT` |
| **Phase 0** | **`0020_saved_search_digest`** | `last_digest_at TIMESTAMPTZ` on saved_searches |
| **Phase 1** | **`0021_email_preferences`** | `email_opt_out BOOLEAN`, `unsubscribe_token TEXT UNIQUE` on users |

Phase 2 (Jobberman ingestion) needs **no migration** — it is code + credentials only.

---

## 5. Environment / operational status

| Item | Status |
|---|---|
| Postgres (Docker `scoutship-postgres-1`) | ✅ Running, all migrations applied |
| Go API (`go run ./cmd/api`) | ✅ Runs, all endpoints live on :8080 |
| Go tests | ✅ All packages pass |
| Flutter analyze / test | ✅ Clean, 4/4 |
| Gemini API key | ✅ New-format key (`AQ.Ab8…`, 53 chars) verified working (HTTP 200 via `?key=` param and `x-goog-api-key` header). Legacy `AIza`-prefix startup check removed from `cmd/api` + `cmd/worker` |
| Worker (`cmd/worker`) | ⚠️ Boots but cannot do useful work — `APIFY_TOKEN` / `JOBBERMAN_ACTOR_URL` empty, no Mailer implementation |
| Postings in DB | ❌ 0 rows — ingestion never run |
| Mail | ❌ Not implemented (Phase 1) |

---

## 6. Recommended order from here

1. **Phase 0** (migrations `0019`–`0020` + worker/scraper fixes) — blocking dependency for mail and ingestion
2. **`/auth/login` rate limit** — before any mail goes live
3. **Phase 1** (Resend; migration `0021`) — requires verified sending domain
4. **Phase 2** (Apify credentials + ingest service + admin trigger)
5. **Phase 3 leftovers** — screenshot serving, posting-detail screen
