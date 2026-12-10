# API Completion Plan

**Status:** Proposed — awaiting approval
**Date:** 7 December 2026
**Decisions locked:** Resend for email · Apify actor for Jobberman · build all four phases in order.

---

## Why this plan exists

The app has a working login and a working UI shell, but the data pipeline behind
it is only half real:

| Area | Current state |
|---|---|
| Jobberman scraper | Written against an **Apify actor**, but `APIFY_TOKEN` and `JOBBERMAN_ACTOR_URL` are empty, so it has never fetched anything. 0 postings in the DB. |
| Mail | Only an `alerts.Mailer` interface exists. No implementation. The worker **marks alerts as sent without sending them**, permanently losing them. |
| Alert matching | `pending_alerts` has no unique constraint, so `ON CONFLICT DO NOTHING` never fires and matches are re-inserted every scrape. `last_alerted_at` is read but never written. `frequency` is ignored. |
| Scraper data | `deadline`, `postedAt`, `skill_tags`, `location_type`, `opportunity_type` are all dropped on the floor even though the model and DB support them. |
| Review screenshots | `image_path` points at a local filesystem path with **no endpoint to serve it**. |
| Saved searches | Can be created by the app; cannot be listed, edited, or deleted. |

So the order is deliberate: **fix correctness → make email real → make
ingestion real → fill in the read APIs the app needs.**

---

## Ground rules for every phase

1. `go build ./...`, `go vet ./...`, `go test ./...` stay green.
2. `flutter analyze` and `flutter test` stay green after Flutter changes.
3. Every schema change is a new numbered migration (next: `0012`). No editing old ones.
4. Every endpoint change updates `docs/endpoints-consumption.md` and `Learninng.md`.
5. No endpoint is marked done until it has a test and a manual `curl`/PowerShell check.
6. New external calls are behind an interface so they can be faked in tests.

---

# Phase 0 — Fix the pipeline (do this first)

**Goal:** alerting and ingestion become correct and observable *before* we add
email sending and real scraping. Everything after this phase depends on it.

### 0.1 Never mark an alert sent unless it actually sent

- Refactor `dispatchJob` in `cmd/worker/main.go` to call an injected `mail.Sender`.
- On send error: leave `sent_at` NULL, increment `send_attempts`, record `last_error`, log it.
- If no mailer is configured: **skip dispatch entirely** (log a warning) rather than marking rows sent.
- Add retry with backoff: skip rows where `send_attempts >= 5` and `last_error` is set (dead-letter), so one bad address doesn't block the queue.

**Files:** `cmd/worker/main.go`, `internal/alerts/alerts.go`

### 0.2 Stop duplicate alert rows

- Migration `0012_pending_alerts_dedup.up.sql`:
  - delete existing duplicates (`keep min(id)` per `(saved_search_id, posting_id)`),
  - `CREATE UNIQUE INDEX pending_alerts_saved_search_posting_key ON pending_alerts (saved_search_id, posting_id)`,
  - partial index `ON pending_alerts (id) WHERE sent_at IS NULL` for `FetchDue`.
- This makes the existing `ON CONFLICT DO NOTHING` actually work.

### 0.3 Advance the matching window

- `EnqueueMatches` currently uses `p.created_at > COALESCE(s.last_alerted_at, epoch)`.
- Capture `jobStart := time.Now()` before the scrape, pass it in, and after enqueue set `saved_searches.last_alerted_at = jobStart` for searches that produced matches.
- Do **not** use `now()` after the insert: a posting created between insert and update would be skipped forever. The job-start watermark is the safe choice.

**File:** `internal/alerts/alerts.go` (`EnqueueMatches(ctx, since time.Time)`)

### 0.4 Honour `frequency`

- Migration `0013_saved_search_digest.up.sql`: add `saved_searches.last_digest_at TIMESTAMPTZ`.
- `FetchDue` returns only searches where:
  - `is_active = TRUE`, and
  - `last_digest_at IS NULL OR now() - last_digest_at >= (frequency = 'weekly' ? 7 days : 1 day)`.
- After a successful dispatch, set `last_digest_at = now()`.
- This separates two different clocks: `last_alerted_at` = *what's new*, `last_digest_at` = *when we last emailed*.

### 0.5 Populate the fields the scraper throws away

Update `normalize()` in `internal/scrapers/jobberman/scraper.go`:

| Field | Rule |
|---|---|
| `PostedAt` | parse `postedDate`; try RFC3339, `2006-01-02`, `2 January 2006`, `02/01/2006` |
| `Deadline` | parse `deadline` with the same layouts |
| `LocationType` | contains "remote" → remote; "hybrid" → hybrid; non-empty → onsite; else unspecified |
| `OpportunityType` | title/category contains "intern"/"graduate trainee"/"scholarship" → matching enum; else NULL |
| `SkillTags` | leave empty until the actor provides them (documented, not guessed) |
| `Description` | strip HTML tags and unescape entities before storing |

Parsing lives in small helpers so they can be unit-tested without network.

### 0.6 Harden the Apify call

- Check `resp.StatusCode`; non-2xx returns `fmt.Errorf("apify: %s: %s", status, snippet)`.
- Cap the response body (`io.LimitReader`, e.g. 10 MB).
- Raise the client timeout to **120s** (sync actor runs take minutes, not seconds).
- One retry on 5xx/network error with a short backoff.

### 0.7 Apply `deadline_window_days` and drop expired postings

In `EnqueueMatches`, add:

```sql
AND (s.deadline_window_days IS NULL OR p.deadline IS NULL
     OR p.deadline <= (now() + make_interval(days => s.deadline_window_days))::date)
AND (p.deadline IS NULL OR p.deadline >= now()::date)
```

### 0.8 Tests

- Table-driven `normalize()` test: date layouts, location type, opportunity type, HTML stripping.
- `httptest` test for `Fetch`: 200 happy path, 401, 500, oversized body, malformed JSON.
- Integration test for `EnqueueMatches`: run twice → no duplicate rows; watermark advances; deadline window respected.

### Phase 0 acceptance

- [ ] Running the worker twice against the same fixture creates zero duplicate alerts.
- [ ] With no mailer configured, no alert row gets `sent_at`.
- [ ] `last_alerted_at` advances after a scrape; `last_digest_at` only after a send.
- [ ] Postings carry deadline/posted_at/location_type when the actor provides them.
- [ ] All Go tests pass.

---

# Phase 1 — Mail API (Resend)

**Goal:** a real, safe alert email — one digest per saved search, on its own
frequency, with unsubscribe and retries.

### 1.1 `internal/mail` package

```go
type Message struct {
    To, Subject, HTML, Text string
    IdempotencyKey          string
}

type Sender interface {
    Send(ctx context.Context, m Message) error
}
```

- `ResendSender`: `POST https://api.resend.com/emails`, `Authorization: Bearer <key>`, JSON body. No SDK dependency — one HTTP call.
- `LogSender`: writes the full message to the log (and optionally `./tmp/mail/`) for local dev and tests.
- Both validate the response status and return a typed error.

### 1.2 Config

`internal/config/config.go`:

- `MAIL_PROVIDER` (`resend` | `log`, default `log`)
- `MAIL_API_KEY` — **no longer unconditionally required**; required only when `MAIL_PROVIDER=resend`
- `MAIL_FROM_ADDRESS`, `MAIL_FROM_NAME`, `APP_BASE_URL`
- Validate at startup and fail with a clear message, not a silent empty token.

> Current `required:"true"` on `MailAPIKey` is misleading: godotenv creates the key with an empty value, so envconfig accepts it and the worker boots with no credentials. Phase 1 replaces this with explicit validation.

### 1.3 Templates (`internal/mail/templates.go`)

- `html/template` + `text/template`, both rendered from one data struct.
- Digest body: greeting, one row per posting (title, company, location, deadline, link), unsubscribe link.
- Auto-escaping via `html/template`; never string-concatenate user data into HTML.
- Subject: `N new opportunities matching "engineer"` (singular/plural handled).

### 1.4 Digest grouping

- Replace `FetchDue(limit)` with `FetchDueDigests(limit)` returning one entry per saved search containing its pending postings.
- Send **one email per saved search per frequency window**, not one per posting.
- Order by user, then search, so logs are readable.

### 1.5 Unsubscribe + preferences

- Migration `0014_email_preferences.up.sql`:
  - `users.email_opt_out BOOLEAN NOT NULL DEFAULT FALSE`
  - `users.unsubscribe_token TEXT NOT NULL DEFAULT encode(gen_random_bytes(16),'hex')` (or `gen_random_uuid()::text` on PG ≥ 13)
  - unique index on `unsubscribe_token`
- `GET /unsubscribe?token=...` (public): sets `email_opt_out = TRUE`, returns a small HTML confirmation. Invalid token → 404.
- `POST /unsubscribe` with body for one-click (`List-Unsubscribe-Post`) later; GET is enough for v1.
- `EnqueueMatches` and `FetchDueDigests` skip `email_opt_out = TRUE`.
- Every outgoing message carries `List-Unsubscribe` and `List-Unsubscribe-Post: List-Unsubscribe=One-Click` headers.

### 1.6 Dispatch safety

- Sequential sends with a 250 ms gap (Resend's default limit is 2 req/s).
- Idempotency key: `alert-digest-<saved_search_id>-<last_digest_at unix>` so a retry cannot double-send.
- Mark `sent_at` only after the provider returns 2xx.
- On failure: keep rows pending, record the error, retry next tick.

### 1.7 Docs and tests

- `.env.example`: all mail vars.
- `docs/endpoints-consumption.md`: `/unsubscribe`.
- Tests: template golden output, `ResendSender` against `httptest` (assert URL, auth header, payload), unsubscribe handler, "failed send does not mark sent".

### Phase 1 acceptance

- [ ] `MAIL_PROVIDER=log` produces a readable digest in the log with a working unsubscribe URL.
- [ ] With a real Resend key, the email arrives and the unsubscribe link stops future sends.
- [ ] A provider 500 leaves the alert pending and retries; it is never marked sent.
- [ ] No email is sent to `email_opt_out = TRUE`.

### Prerequisites from you

- A **verified sending domain** for Resend (DNS: SPF, DKIM, ideally DMARC).
  `alerts@scoutship.ng` is the current from-address — is that domain owned and verified?
- If the domain is not ready, Phase 1 ships on `LogSender` and switches to Resend with one env change.

---

# Phase 2 — Jobberman via Apify

**Goal:** real postings in the database, from a scheduled and manually
triggerable ingestion path.

### 2.1 Credentials and validation

- Obtain `APIFY_TOKEN` and the actor run URL (`.../run-sync-get-dataset-items`).
- Worker fails fast with an actionable message if either is empty.
- Document both in `.env.example` and the README.

### 2.2 Extract ingestion into a reusable service

- New `internal/ingest` with `Run(ctx) (Result, error)`:
  fetch → normalize → upsert → enqueue matches.
- `cmd/worker` calls it on cron; the API can call the same function.
- This is the refactor that prevents "worker logic" and "admin trigger" from drifting.

### 2.3 Manual trigger endpoint

- `POST /admin/scrape` (admin only) → runs `ingest.Run` synchronously (or returns `202` and a job id if it proves slow).
- Response: `{ "fetched": 120, "inserted": 87, "duplicates": 33, "alerts_enqueued": 12 }`.
- Lets you test the pipeline without waiting for 06:00.

### 2.4 Verify against real actor output

- Run once, inspect 20 rows, then adjust `normalize()` mappings to the actor's actual field names/values.
- Confirm descriptions are clean and deadlines parse.
- If the actor returns `category` values outside the current mapping, extend `mapJobbermanCategory` rather than guessing at insert time.

### 2.5 Scheduling

- Keep `0 6 * * *`, but move the cron expression to config (`SCRAPE_CRON`) so it can be changed without a rebuild.
- Log job duration, fetched, inserted, duplicates.

### 2.6 Not in scope

- Building a direct HTML scraper. Revisit only if Apify cost/quality becomes a problem.
- Adding MyJobMag/Jobzilla. The `internal/ingest` shape makes it easy later.

### Phase 2 acceptance

- [ ] `POST /admin/scrape` returns non-zero `inserted` against the real actor.
- [ ] Postings appear in `GET /postings` with deadline/location/field populated.
- [ ] A second run inserts 0 new rows (dedup works).
- [ ] Alerts are enqueued for matching saved searches, once.

---

# Phase 3 — Missing read endpoints

**Goal:** fill the gaps the app already needs, then wire the app to them.

### 3.1 Serve review screenshots

- `GET /admin/submissions/{id}/image` (reviewer/admin).
- Look up `image_path`, resolve it, and refuse anything outside `uploads/submissions/` (path-traversal guard).
- Return the bytes with the sniffed content type and `Cache-Control: private, max-age=300`.
- 404 if the row or file is missing.
- Alternative considered and rejected: a static `/uploads/*` file server — it would expose every screenshot without an auth check.

### 3.2 Saved-search CRUD

- `GET /saved-searches` — current user's searches, newest first.
- `PATCH /saved-searches/{id}` — edit queries/frequency, or `{"is_active": false}` to pause.
- `DELETE /saved-searches/{id}` — soft delete (`is_active = false`); hard delete is a later admin action.
- Every query filters `user_id = <token user>`; a foreign id returns 404, not 403 (no existence leak).

### 3.3 Posting detail

- `GET /postings/{id}` — approved/auto_approved only; includes description, deadline, posted_at, field, opportunity_type, external_ref.
- 404 for pending/rejected or missing rows.

### 3.4 Pagination

- `/postings?limit=&offset=` (default 50, cap 100) plus `ORDER BY posted_at DESC NULLS LAST, id DESC` for stable paging.
- Response stays a JSON array for compatibility; add `X-Total-Count` header later if needed.
- Update `BrowseHandler` to accept `limit`/`offset`.

### 3.5 `/me`

- `GET /me` (authenticated) → `{ id, email, role, can_repost, interest_fields, interest_types }`.
- Lets the app hide admin/reviewer UI and stop hard-coding identity.

### 3.6 Admin sources read

- `GET /admin/sources` → id, name, source_type, is_active, last successful run if we add it.
- Pairs with the existing `POST /admin/sources`.

### 3.7 Flutter wiring (same phase)

- Browse: pagination (load more / infinite scroll).
- Alerts: list saved searches, pause/resume, delete.
- Review: open the screenshot endpoint (admin/reviewer only).
- Hide admin tabs based on `/me`.

### Phase 3 acceptance

- [ ] Screenshot endpoint returns an image only for an authenticated reviewer.
- [ ] Path traversal (`../`) is rejected.
- [ ] A user cannot read or delete another user's saved search.
- [ ] `GET /postings` respects limit/offset and returns stable pages.
- [ ] `flutter analyze` and `flutter test` pass with the new calls.

---

## Migrations summary

| # | Name | Phase |
|---|---|---|
| `0012` | `pending_alerts_dedup` — unique index + send attempt columns | 0 |
| `0013` | `saved_search_digest` — `last_digest_at` | 0 |
| `0014` | `email_preferences` — opt-out + unsubscribe token | 1 |

---

## Risks and mitigations

| Risk | Mitigation |
|---|---|
| Resend domain not verified → nothing sends | Ship `LogSender` first; switch provider with one env var |
| Apify actor output differs from the assumed JSON | Run once against the real actor and adjust `normalize()` before scheduling |
| Scraping ToS / legal exposure | Prefer the Apify-managed actor now; pursue a partner feed long-term |
| Email deliverability (spam folder) | Verify SPF/DKIM/DMARC; send from a real domain; use `List-Unsubscribe` |
| Abuse: email-only accounts + mail sending | Add `httprate` limiting to `/auth/login` before enabling production mail (small task, fold into Phase 1) |
| Duplicate digest emails | Unique index (0.2) + idempotency key (1.6) + dispatch watermark (0.4) |

---

## Open questions (answer before Phase 1/2 starts)

1. **Sending domain:** is `scoutship.ng` owned and available for DNS records? If not, which domain should Resend use?
2. **Apify account:** do you already have a token and actor, or should I document the setup steps?
3. **Digest shape:** one email per saved search (proposed), or one combined email per user per day?
4. **Unsubscribe scope:** global opt-out (proposed) or per saved search?

---

## Suggested execution cadence

| Session | Work |
|---|---|
| 1 | Phase 0 complete (bugs + migrations + tests) |
| 2 | Phase 1 complete (mail package, templates, unsubscribe, tests) |
| 3 | Phase 2 complete (ingest service, admin trigger, real Apify run) |
| 4 | Phase 3 complete (read endpoints + Flutter wiring) |

Each session ends with: build/vet/test green, docs updated, and a manual check written down.
