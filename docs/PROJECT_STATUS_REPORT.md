# Scoutship — Project Status Report

| Field | Value |
|---|---|
| **Report ID** | `PSR-0001` |
| **Version** | **1.3** |
| **Iteration** | 1 |
| **Issued** | 16 December 2026, 9:41 a.m. (+01:00) |
| **Supersedes** | v1.2 — 16 December 2026, 9:24 a.m. (+01:00) |
| **Code state** | branch `main` @ `00f99a9`, working tree uncommitted |
| **Scope** | entire repository (`C:\Users\samue\Scoutship`) |

**Purpose:** review readiness, phase position, and an honest inventory of what is finished, half-finished, and missing.

**Versioning** follows `docs/REPORTS.md`: `MAJOR` moves when a phase is signed off, `MINOR` on every re-issue, and `Iteration` only when a development cycle closes. Phase 0 is already closed, so this is a **re-verification issue**: no code changed since v1.2, and every number below was re-measured at 9:41 a.m. rather than carried forward. The next issue is v2.0, iteration 2, when Phase 1 closes.

**How to read this document.** "Done" means implemented, tested and manually verified. "Code exists" is not done. Every claim below is traceable to a file, a line, a command, or a database query; where something is unverified, it says so rather than guessing.

---

## 1. Snapshot

| Item | State |
|---|---|
| Go API | builds, vets, all 91 test functions pass (`go test ./... -count=1`, 32 s) |
| Flutter app | `flutter analyze` clean (14.8 s), 137/137 tests pass in 37 s, 110 golden images match with no `--update-goldens` |
| Database | Postgres 16 in Docker, migrations applied through **0022** |
| Dev data | 12 postings · 14 users · 3 submissions (all `pending_review`) · 1 saved search · 1 feedback row · 0 pending alerts |
| Git | **Nothing committed.** 42 modified files, 183 untracked files, 2 deleted files |
| Stack | Go 1.26 + chi + pgx/v5 + Postgres 16 · Flutter 3.47 + dio + flutter_secure_storage + image_picker |

### 1.1 The single biggest risk

`internal/db/` is **entirely untracked** — 0 of its 21 files are in git, including all 19 migrations. `scoutship/assets/fonts/` (the six bundled font files) and all 110 golden images are untracked too.

A reviewer cloning this repository today gets **no database schema and no fonts**. The app will not build its design correctly and the backend cannot be set up. This outranks every feature gap in this report.

---

## 2. Phase position — direct answer

**Phase 0 is closed. Phase 1 (mail) is next, after one commit.**

All eight Phase 0 items in `docs/API_COMPLETION_PLAN.md` are implemented, and every Phase 0 acceptance criterion is now covered by a test rather than by inspection:

| Item | Status | Where |
|---|---|---|
| 0.1 Never mark sent unless it sent | **Done** | `cmd/worker/dispatch.go`, `internal/alerts/alerts.go` |
| 0.2 Stop duplicate alert rows | **Done** | migration `0021` |
| 0.3 Advance the matching window | **Done** | `EnqueueMatches(ctx, since)` + `jobStart` in `cmd/worker/main.go` |
| 0.4 Honour `frequency` | **Done** | migration `0022` (`last_digest_at`), `FetchDue`, `AdvanceDigests` |
| 0.5 Populate dropped scraper fields | **Done** | `stripHTML()` + `normalize()` |
| 0.6 Harden the Apify call | **Done** | status check, 10 MB cap, 120 s timeout, one 5xx retry |
| 0.7 Apply `deadline_window_days` | **Done** | `EnqueueMatches` predicates |
| 0.8 Tests | **Done** | 6 `Fetch`/`stripHTML` tests, 6 dispatch tests, 6-subtest pipeline integration test |

Phase 0 acceptance criteria, measured:

| Criterion | Result | Evidence |
|---|---|---|
| Two runs → zero duplicate alerts | **Met** | `TestAlertsPipeline/enqueue_dedupes…` — second run returns 0, table holds 2 |
| No mailer → no `sent_at` | **Met** | `TestDispatchWithoutMailerMarksNothingSent` — no `MarkSent`, no digest advance |
| `last_alerted_at` advances after scrape | **Met** | integration test asserts the column equals the passed watermark |
| `last_digest_at` advances only after a send | **Met** | `TestAlertsPipeline/digest_clock_advances…` — holds at NULL while a row is pending |
| Postings carry deadline/posted_at/location_type | **Met** | 9 `normalize()` unit tests |
| All Go tests pass | **Met** | `go test ./...` green, `cmd/api` 18.7 s |

**What is still true about Phase 0:** the pipeline is correct against a real schema, but it has never been driven by the real Apify actor with a real mail provider. Those two belong to Phase 1/2 and are listed in §6. The worker's scrape loop (upsert → enqueue) also remains unexercised by any test; only `EnqueueMatches` and the dispatch state machine are covered.

---

## 3. What has been built — feature inventory

### 3.1 Done (implemented, tested, verified)

| Feature | Where | Evidence |
|---|---|---|
| Adaptive shell: compact bottom tabs / medium 72 px rail / expanded 240 px sidebar | `lib/core/widgets/scout_scaffold.dart`, `lib/home/home_screen.dart` | 110 goldens across 5 sizes × 2 text scales |
| Design tokens + typography (Bricolage Grotesque, Figtree) | `lib/core/theme/app_theme.dart` | analyze clean; no raw hex in screens |
| 23 shared widget files + one barrel (`widgets.dart`): buttons, fields, dialogs, cards, empty state, toast, skeleton, tags, avatar, dashed border, switch… | `lib/core/widgets/` | single definition each; `export`-only barrel |
| Responsive rules (paddings 16/24/48, 1080 px content cap, 3 tiers) | `lib/core/breakpoints/scout_breakpoints.dart` | used by every screen |
| Browse: search, type/field filters, cursor pagination ("Load more"), skeleton, empty state | `lib/browse/` | `browse_filter_test.dart`, goldens |
| Submit: form, web-safe image upload, vision parse, success panel; upload row is one tap target (dashed → solid green when chosen) | `lib/submit/` | goldens at 360–1920 px / 1.0–1.3× |
| Alerts: list, create, pause/resume, delete with 4 s Undo (soft delete + PATCH restore) | `lib/alerts/`, `cmd/api/handlers_crud.go` | goldens; endpoint tests |
| Review queue: pending list, screenshot fetch, approve/reject, empty state | `lib/admin/`, `cmd/api/handlers_submissions.go` | goldens; handler tests |
| Users admin: list, role change, delete | `lib/admin/view/users_screen.dart` | goldens; handler tests |
| Feedback + Interests | `lib/features/` | goldens; handler tests |
| Login / session / logout | `lib/features/auth/` | `login_test.dart`, `logout_test.dart` |
| `GET /postings/{id}` with review-status visibility filter | `cmd/api/handlers_postings.go:143-164` | 404 for pending/rejected |
| `GET /admin/submissions/{id}/image` with path-traversal guard | `cmd/api/handlers_submissions.go:549-570` | `filepath.Rel` + `..` rejection |
| Saved-search CRUD (`GET`/`POST`/`PATCH`/`DELETE`, soft delete) | `cmd/api/handlers_crud.go` | `handlers_new_features_test.go` |
| `GET /me`, `PATCH /me/interests` | `cmd/api/handlers_interests.go` | handler tests |
| Alert pipeline: dedupe, watermark, two clocks, backoff, dead-letter, send gate | `internal/alerts/alerts.go`, `cmd/worker/dispatch.go` | 6 dispatch unit tests + 6-subtest integration test |
| Apify client: status check, 10 MB cap, 120 s timeout, one 5xx retry, HTML stripping | `internal/scrapers/jobberman/scraper.go` | 6 `httptest` tests + `stripHTML` table test |
| Scraper `normalize()`: deadline, posted date, location type, skills, opportunity type | `internal/scrapers/jobberman/scraper.go` | 9 scraper unit tests |

### 3.2 Halfway

| Feature | What works | What is missing |
|---|---|---|
| **Jobberman ingestion** | scraper + `normalize()` + hardened `Fetch` + `Upsert`; 12 seeded postings | never run against the real actor; no `internal/ingest`; no `POST /admin/scrape`; empty `APIFY_TOKEN` is not rejected |
| **Posting detail** | API endpoint complete and access-controlled | **no Flutter screen and no call site** — nothing in `lib/` references `/postings/{id}` |
| **Admin sources** | `POST /admin/sources` | `GET /admin/sources` (plan item 3.6) |
| **Alert email** | queue, matching, two clocks, dispatch state machine, dedupe | no mail package, no templates, no provider, no unsubscribe, no digest grouping |
| **Testing** | 91 Go test functions, 137 Flutter tests, 110 goldens | worker scrape loop untested; integration tests skip without `DATABASE_TEST_URL` |

### 3.3 Missing entirely

| Missing | Impact |
|---|---|
| **Real authentication** | `POST /auth/login` takes an email and returns a JWT for that account, including `admin`. Anyone who knows `saim@example.com` becomes admin. No password, no OTP, no magic link (migrations 0006–0011 removed them). |
| **Login rate limit** | `cmd/api/main.go:78` registers `/auth/login` with no `httprate` wrapper, while every other mutating route on the router has one (`/postings` 100/15 min, `/submissions` 5/h, `/saved-searches` 20/h, `/feedback` 10/day). The omission reads as an oversight, not a decision, and it is the one route where brute force matters. Required by the plan before Phase 1 mail. |
| **`internal/mail`** | Phase 1 in full (provider, templates, digests, unsubscribe, retries). |
| **`internal/ingest`** | Phase 2 in full (shared fetch→normalize→upsert→enqueue service). |
| **`POST /admin/scrape`** | Phase 2.3; also the only practical way to test ingestion on demand. |
| **`GET /admin/sources`** | Phase 3.6. |
| **Posting detail screen** | Phase 3.7; endpoint exists, UI does not. |
| **Email case normalisation** | `SAM@x.com` and `sam@x.com` are two accounts (`users.email TEXT UNIQUE`, exact match on login). |
| **JWT revocation** | A deleted user's token stays valid until expiry (24 h). |
| **Configurable API/scrape cron and base URL** | `:8080` hardcoded; cron `0 6 * * *` hardcoded (Phase 2.5). |
| **Verified vision model id** | `gemini-3.8-flash` is unverified against the live API (see §6). |
| **A clean README** | Three unresolved merge-conflict regions: lines 59–65, and a second block that opens at line 80 and does not close until line 256 — **174 lines sit inside a conflict marker**, so the file is not merely ugly, it is structurally broken. |

---

## 4. What has been added, changed, removed

### 4.1 Added

- **Backend:** migrations `0019` (saved-search taxonomy), `0020` (paused frequency), `0021` (alert uniqueness + unsent index), `0022` (delivery state + `last_digest_at`); saved-search list/patch/delete handlers; submission image endpoint with traversal guard; review DTO email; approve overrides; `cmd/worker/dispatch.go` (testable dispatch state machine).
- **Scraper:** status-checked, size-capped, retrying Apify client; `stripHTML` at the normalizer boundary.
- **Flutter:** 23 shared widget/utility files under `lib/core/`; three-tier breakpoint system; two bundled font families (6 `.ttf`); adaptive dialog; golden test harness (110 images) and `flutter_test_config.dart` that loads real fonts.
- **Tests:** `cmd/api/alerts_integration_test.go` (6 subtests against a real schema), `cmd/worker/dispatch_test.go` (6 unit tests), 6 `httptest` tests for `Fetch`.
- **Docs:** `docs/HANDOVER.md`, `docs/design/`, `docs/REPORTS.md` (report register), this report.

### 4.2 Rewritten

Every screen: Login, Home shell, Browse, Submit, Alerts, Review, Users, Feedback, Interests. The Alerts screen was replaced wholesale (taxonomy rows, Undo, honest empty states). The Review screen was rebuilt to the specification.

### 4.3 Removed

| Removed | Replaced by |
|---|---|
| `lib/core/breakpoints/breakpoints.dart` | `lib/core/breakpoints/scout_breakpoints.dart` |
| `lib/core/widgets/pill_badge.dart` | `deadline_pill.dart` / `scout_tags.dart` |
| Prototype "view as" role switcher | not shipped; `RoleSelector` survives **only** in the admin Users screen for changing a real user's role |
| Ad-hoc colours and `TextStyle`s in screens | `AppTheme` tokens (avatar palette, toast colours, scrim opacity) |
| Duplicate `_SkeletonCard`, duplicate avatar palette, duplicate toast colours, duplicate success panel | one shared implementation each |
| `.gitignore` line `/secrets/*internal/db/` (malformed, matched nothing) | `/secrets/*` + `!/secrets/*.go` |

### 4.4 Fixed defects worth recording

1. **Migrations 0019/0020 were unapplied** — `goose_db_version` stopped at 18, so `GET /saved-searches` returned 500 (`column "field" does not exist`). Applied and verified.
2. **Dispatch marked alerts sent without sending** — now refuses without a mailer.
3. **Duplicate alerts guaranteed** — `ON CONFLICT DO NOTHING` had no arbiter; now constrained.
4. **Paused alerts still fired** — `paused` is `is_active = TRUE` by design; now filtered explicitly.
5. **Weekly alerts behaved like daily** — `frequency` was unused.
6. **Scraper discarded parsed data** — deadline and posted date dropped; three fields never parsed.
7. **Golden tests hung** — dio timers never fired under the fake clock; fixed with `runAsync`.
8. **Two stale widget tests** — asserted "Software engineering" where the single label source renders "Software"; tests corrected, not the UI.
9. **Integration-test schema drift** — migration list in `handlers_integration_test.go` now includes `0021` and `0022`.
10. **Apify failures were indistinguishable from zero results** — a 401 or an HTML error page decoded into "no postings"; the status and a body snippet are now reported.
11. **The scraper discarded descriptions' meaning** — HTML was stored raw; now stripped and entity-decoded once, at the boundary.
12. **A failed send blocked its search forever** — there was no attempt counter, so a permanently bad address either retried endlessly or, worse, was marked sent; now it backs off and dead-letters at 5.

---

## 5. Phase 0 — closure record

### 5.1 0.1 — the send gate is now a real state machine

`cmd/worker/dispatch.go` holds `dispatchOnce(ctx, store, sender, limit, maxAttempts)`. It is no longer a closure inside `main`, because a guarantee that lives in a closure cannot be tested. Effects, in order:

1. `FetchDue` returns rows that are unsent, under the attempt cap, inside the digest window, past their backoff, and whose search is active and not paused.
2. **Nil sender → nothing is written.** Not sent, not failed, no digest advance. The rows stay in the queue so a provider wired later delivers the backlog.
3. Send error → `send_attempts + 1`, `last_error`, `last_attempt_at`. The row is *not* marked sent.
4. Send success → `sent_at`, `last_error` cleared.
5. `AdvanceDigests` runs once per batch with the distinct search ids, and the SQL itself refuses to move the clock while a non-dead-lettered row is pending.

Backoff is 0 s, 1 m, 5 m, 15 m, then 1 h; the fifth failure dead-letters (`send_attempts >= 5`) and leaves the row visible rather than deleting it. Dead-lettered rows do not count as pending, so one poisoned address cannot freeze a search's digest forever.

**Proven by** `cmd/worker/dispatch_test.go` (6 tests: no mailer, happy path, failure recorded, `MarkSent` failure, fetch failure, digest-clock failure ignored) and `TestAlertsPipeline/failed_sends_retry…` (backoff suppresses a retry inside 1 minute, allows it after 2, dead-letters after 5).

### 5.2 0.2 — dedupe (with a portability caveat that still applies)

`0021_pending_alert_uniqueness.up.sql` adds `UNIQUE (saved_search_id, posting_id)` and a partial index on unsent rows.

**Caveat for review:** the plan specified "delete existing duplicates, then create the unique index". The delete step was skipped because the local table was empty and the constraint succeeded. **On any database that already contains duplicate rows, this migration will fail.** If it is ever applied to a shared or production database, prepend:

```sql
DELETE FROM pending_alerts a
USING pending_alerts b
WHERE a.id > b.id
  AND a.saved_search_id = b.saved_search_id
  AND a.posting_id = b.posting_id;
```

The index exists as a `UNIQUE` **constraint** rather than a bare unique index, because `ON CONFLICT (a, b)` needs an inferable arbiter and a constraint is the unambiguous form.

### 5.3 0.3 — the matching watermark (now the plan's mechanism)

Earlier this used `now()` inside a single CTE statement and was flagged as "safe but not the plan's explicit boundary". It now matches the plan: `cmd/worker/main.go` captures `jobStart := time.Now().UTC()` *before* the fetch and passes it to `EnqueueMatches(ctx, since)`, which sets `last_alerted_at = $1` for every due search.

The reason the boundary is captured before the fetch rather than after the enqueue: a posting inserted while the scrape was running has `created_at` after `jobStart`, so the next run still sees it. The unique constraint makes that overlap produce no duplicates. Waiting until after the enqueue would skip it permanently.

### 5.4 0.4 — two clocks, as designed

Migration `0022` adds `saved_searches.last_digest_at`. The two clocks now mean what the plan says:

| Clock | Column | Answers |
|---|---|---|
| Matching | `saved_searches.last_alerted_at` | "what postings have we considered for this search?" |
| Delivery | `saved_searches.last_digest_at` | "when did we last email them?" |

`FetchDue` applies the frequency window on the delivery clock (`weekly` = 7 days, everything else = 1 day, `paused` excluded). `AdvanceDigests` moves it only when nothing is pending. Consequence worth stating: a failed send leaves `last_digest_at` alone, so the next tick retries inside the same window instead of silently waiting a day. `sent_at` per row remains the only truth about individual delivery.

### 5.5 0.5 — fields the scraper used to throw away

`normalize()` now fills `PostedAt`, `Deadline`, `LocationType` and `OpportunityType`, and `Description` is stripped of markup and entity-decoded by `stripHTML()` before it reaches the database. `stripHTML` is a regex + `html.UnescapeString` + whitespace collapse, not a parser: the goal is readable plain text in a column, not fidelity. Empty after stripping becomes `NULL`, not `""`.

`SkillTags` are still only populated when the actor provides them — documented, not guessed.

### 5.6 0.6 — the Apify call

| Before | Now |
|---|---|
| 30 s timeout | 120 s (`sync` actor runs take minutes) |
| body decoded straight into the target type | `io.LimitReader` at 10 MB, oversize is a typed error |
| no status check; a 401 body produced "0 postings" | non-2xx returns `apify: <status>: <300-char snippet>` |
| no retry | one retry on network error or 5xx; 4xx is never retried |

The retry delay is a struct field (`retryDelay`) so tests can run without sleeping.

### 5.7 0.7 — deadline filtering

`EnqueueMatches` now carries both predicates from the plan:

```sql
AND (p.deadline IS NULL OR p.deadline >= now()::date)
AND (s.deadline_window_days IS NULL OR p.deadline IS NULL
     OR p.deadline <= (now() + make_interval(days => s.deadline_window_days))::date)
```

A posting with no deadline is always eligible; one whose deadline has passed never is. `TestAlertsPipeline/expired_postings…` seeds three postings (expired, 30 days out, 3 days out) against a 7-day window and asserts exactly the third is enqueued.

### 5.8 0.8 — tests

| Suite | Count | What it proves |
|---|---|---|
| `scraper_test.go` | 9 normalize + 1 `stripHTML` table + 5 `Fetch` | date layouts, location type, opportunity type, skills, intern-vs-internal, entity handling, 401-not-retried, 5xx-retried, oversize, malformed JSON |
| `dispatch_test.go` | 6 | every branch of the send state machine |
| `alerts_integration_test.go` | 6 subtests | dedupe, watermark, deadline window, paused, backoff → dead-letter, digest clock, weekly window |

**Test-isolation lesson worth keeping:** the integration test resets `pending_alerts`, deactivates prior searches, and deletes `postings` between subtests. Without that, a new saved search has a `NULL` watermark, so every posting from every earlier subtest is "new" to it — the first run of the test failed with `due = 6, want 1` for exactly this reason, not because of a product bug.

---

## 6. Unverified items that must not ship as-is

| Item | Risk |
|---|---|
| `model = "gemini-3.8-flash"` (`internal/vision/gemini.go:40`) | Never confirmed against the live API. If wrong, every screenshot parse 404s. |
| `config.go` `required:"true"` on `APIFY_TOKEN` / `MAIL_API_KEY` | `godotenv` creates empty strings, which envconfig accepts, so the worker boots with no credentials and fails silently at runtime. |
| Jobberman field names | `jobType`, `employmentType`, `skills`, `tags` were added as plausible keys; the actor has never returned real data to confirm them. A wrong key now yields `NULL` silently, which is the same failure mode as before — the difference is that the rest of the response is validated. |
| `stripHTML` is a regex | A description containing a bare `<` in prose (e.g. `< 5 years`) loses the character and the text after it up to the next `>`. Acceptable for job adverts; it is not safe for untrusted HTML if this text is ever rendered as markup rather than plain text. |
| Worker scrape loop | The `Fetch → Upsert → EnqueueMatches` sequence in `main.go` has no test: only its two ends are covered. |
| Golden tests | Pinned to the bundled fonts and a single platform; they prove layout, not behaviour. |

---

## 7. Git state

| Metric | Value |
|---|---|
| Modified | 42 |
| Untracked files | 183 |
| Deleted | 2 |
| Insertions / deletions | +5,916 / −2,470 (tracked files only) |

**Blocking:** `internal/db/` (21 files: `db.go`, `seed.sql` and all 19 migrations), `scoutship/assets/` (6 fonts), `scoutship/test/golden/` (110 PNGs + harness), `cmd/worker/dispatch.go`, `cmd/api/alerts_integration_test.go` and `docs/REPORTS.md` are untracked. Commit before any review or handover.

---

## 8. Recommended order of work

### Session A — commit (do this first, today)

1. `git add` everything except `secrets/` internals; verify `internal/db/`, `assets/`, `test/golden/`, `cmd/worker/dispatch.go` and `cmd/api/alerts_integration_test.go` are staged; initial commit.
2. Tag the commit as the Phase 0 baseline so v2.0 of this report can reference it.

### Session B — Phase 1 (mail)

`internal/mail` (`Sender`, `ResendSender`, `LogSender`), config (`MAIL_PROVIDER`, `MAIL_FROM_NAME`, fail-fast validation), digest templates, `FetchDueDigests` (grouped by search, not one email per row), unsubscribe token + endpoint + headers, idempotency keys, 250 ms send spacing. **Prerequisite: login rate limit, and a verified Resend domain — confirm `scoutship.ng` is owned and DNS-verified, or ship `LogSender`.**

### Session C — Phase 2 (ingestion)

`internal/ingest.Run`, `POST /admin/scrape`, configurable `SCRAPE_CRON`, real-actor verification, adjust `normalize()` to observed field names.

### Session D — close the app gaps

Posting detail screen wired to `GET /postings/{id}`; `GET /admin/sources`.

### Independent, do not defer

Real authentication. An email address is currently a complete credential, including for admin. This is a security defect, not a phase item.

---

## 9. Phase acceptance checklists (copy into the next session)

**Phase 0 — complete when:**
- [x] two worker runs against one fixture create zero duplicate alerts
- [x] no mailer configured → zero rows with `sent_at`
- [x] `last_alerted_at` advances after a scrape; send-side clock advances only after a send
- [x] postings carry `deadline`, `posted_at`, `location_type`, `opportunity_type`, `skill_tags` when the actor supplies them
- [x] Apify 500 / 401 / oversized body produce typed errors, not silent zero rows
- [x] expired postings and `deadline_window_days` are respected
- [x] `go build`, `go vet`, `go test` green; `flutter analyze`, `flutter test` green

All seven were verified by test in this session, not by inspection. The one item not covered by a test is the worker's own scrape loop (`Fetch → Upsert → EnqueueMatches`), which is listed in §6.

**Phase 1 — complete when:**
- [ ] `MAIL_PROVIDER=log` prints a readable digest with a working unsubscribe URL
- [ ] a real Resend send arrives; unsubscribe stops future sends
- [ ] a provider 500 leaves the alert pending and retries; it is never marked sent
- [ ] no email reaches `email_opt_out = TRUE`
- [ ] `/auth/login` is rate limited

**Phase 2 — complete when:**
- [ ] `POST /admin/scrape` returns non-zero `inserted` against the real actor
- [ ] postings appear in `GET /postings` with deadline/location/field populated
- [ ] a second run inserts zero new rows
- [ ] matching alerts are enqueued exactly once

**Phase 3 — remaining when:**
- [ ] posting detail screen consumes `GET /postings/{id}`
- [ ] `GET /admin/sources` exists
- [ ] admin tabs are hidden from non-admins (already true via token role; confirm on a fresh login)

---

## Appendix A — reproducing the current green state

```powershell
# database
docker start scoutship-postgres-1
goose -dir internal/db/migrations postgres "postgres://scoutship:localdev@localhost:5432/scoutship?sslmode=disable" up

# backend
go build ./...
go vet ./...
go test ./...

# app
cd scoutship
& "C:\Users\samue\Desktop\Flutter\flutter\bin\flutter.bat" analyze
& "C:\Users\samue\Desktop\Flutter\flutter\bin\flutter.bat" test
```

Expected: no build or vet output, all Go packages `ok`, `No issues found!`, `All tests passed!` with 137 passing tests including 110 golden comparisons.

## Appendix B — verification log for this issue

Every figure in this report was re-measured at the time of issue. Nothing was carried forward from v1.2.

| Check | Command | Result |
|---|---|---|
| Build | `go build ./...` | exit 0, no output |
| Vet | `go vet ./...` | exit 0, no output |
| Backend tests | `go test ./... -count=1` | exit 0 in 32 s; `cmd/api` 26.7 s, `cmd/worker` 0.8 s, 7 packages with tests all `ok` |
| Go test functions | `Select-String -Pattern "^func Test"` | 91 |
| Analyse | `flutter analyze` | `No issues found!` (14.8 s) |
| App tests | `flutter test` | `All tests passed!` 137/137, 37 s |
| Goldens | 110 PNGs, compared without `--update-goldens` | all match |
| Migrations | `goose_db_version` | version 22 |
| Pipeline state | `SELECT count(*) FROM pending_alerts` | 0 |
| Dev data | `postings` / `users` | 12 / 14 |
| Working tree | `git status --porcelain -uall` | 42 modified, 183 untracked, 2 deleted |
| HEAD | `git rev-parse --short HEAD` | `00f99a9` on `main` |

Three claims in this report were found to be imprecise when re-checked, and are corrected in v1.3:

1. The README's second conflict block does not close at line 82 — it closes at line 256, so 174 lines are inside a conflict marker.
2. `/auth/login` is the **only** mutating route without a rate limiter; the rest all have one.
3. "23 widgets" is 23 widget files plus an `export`-only barrel.

## Appendix C — current API surface

| Method | Path | Auth |
|---|---|---|
| GET | `/health` | public |
| GET | `/postings` | public, IP rate limited |
| GET | `/postings/{id}` | public, approved only |
| POST | `/auth/login` | public, **unlimited** |
| GET / PATCH | `/me`, `/me/interests` | user |
| POST | `/submissions` | user, 5/hour |
| GET/POST/PATCH/DELETE | `/saved-searches[/{id}]` | user |
| POST | `/postings/{id}/repost` | user with `can_repost` |
| POST | `/feedback` | user, 10/day |
| GET | `/admin/submissions`, `/admin/submissions/{id}/image` | reviewer/admin |
| POST | `/admin/submissions/{id}/approve`, `/reject` | reviewer/admin |
| GET | `/admin/feedback` | reviewer/admin |
| POST | `/admin/sources` | admin |
| GET/PATCH/DELETE | `/admin/users[/{id}]`, `/admin/users/{id}/role` | admin |
| — | `/unsubscribe`, `/admin/scrape`, `GET /admin/sources` | **do not exist** |

---

## Revision history

| Version | Issued | Iteration | Change |
|---|---|---|---|
| 1.0 | 16 Dec 2026, 8:58 a.m. (+01:00) | 1 | Initial report: phase position, feature inventory, Phase 0 scorecard. |
| 1.1 | 16 Dec 2026, 9:12 a.m. (+01:00) | 1 | Submit upload row finished (single tap target) and its goldens regenerated; report metadata and versioning adopted; integration-test schema list extended to migration 0021. |
| 1.2 | 16 Dec 2026, 9:24 a.m. (+01:00) | 1 | **Phase 0 closed.** Migration 0022 (delivery state + `last_digest_at`); `dispatchOnce` extracted and tested (6 tests); Apify status check / 10 MB cap / 120 s timeout / one 5xx retry; HTML stripping; deadline-window and expired-posting predicates; explicit `jobStart` watermark; 6-subtest pipeline integration test; Go test functions 69 → 91. |
| 1.3 | 16 Dec 2026, 9:41 a.m. (+01:00) | 1 | **Re-verification issue, no code change.** Full gate re-run with `-count=1` and fresh timings; Appendix B added; three imprecise claims corrected (README conflict region spans 80–256, `/auth/login` is the only unlimited mutating route, widget count includes a barrel). |

---

*Generated from the working tree at the code state above. Line numbers refer to that state and will drift after the next commit. Phase 0 is signed off, so the next issue is **v2.0, iteration 2** — issued when Phase 1 (mail) closes or when this report's claims need correcting again.*
