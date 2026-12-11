<p align="center">
  <img src="https://img.shields.io/badge/Go-1.26-00ADD8?logo=go&logoColor=white" alt="Go">
  <img src="https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter&logoColor=white" alt="Flutter">
  <img src="https://img.shields.io/badge/PostgreSQL-16-4169E1?logo=postgresql&logoColor=white" alt="Postgres">
  <img src="https://img.shields.io/badge/Gemini-Vision-8E75B2?logo=google&logoColor=white" alt="Gemini">
</p>

# Scoutship

Scoutship surfaces internship, job, and graduate-program opportunities that
would otherwise arrive late, get missed, or go to the wrong audience — the
problem of seeing a UK-only internship shared with a Nigeria-based candidate
who needed something local, or hearing about a deadline after it's already
passed.

Opportunity information circulates informally — Instagram posts and comments,
LinkedIn shares, WhatsApp/Telegram forwards — faster than it circulates
formally, and existing job boards don't capture that informal layer.
Scoutship combines automated aggregation with a human review layer to close
that gap, rather than betting everything on scraping alone.

---

## Architecture

```
┌──────────────┐     ┌─────────────────┐     ┌──────────────┐
│ Flutter app  │────▶│  Go API (chi)   │────▶│  PostgreSQL  │
│ web/desktop  │◀────│  localhost:8080 │◀────│  (pgx)       │
└──────────────┘     └────────┬────────┘     └──────────────┘
                              │
                   ┌──────────▼─────────┐
                   │  Worker (cron)     │
                   │  scrape + alerts   │
                   └──────┬──────┬──────┘
                          │      │
                  ┌───────▼──┐ ┌─▼──────┐
                  │  Apify   │ │ Mail   │
                  │ (scraper)│ │(Resend)│
                  └──────────┘ └────────┘
```

Three sourcing layers run in parallel, because no single method captures
everything:

1. **Aggregator scraping** — pulls structured listings from Nigerian job
   aggregators (starting with Jobberman via an Apify actor).
2. **Monitored channels** — a curated list of public Telegram channels and
   high-signal social accounts, polled on a schedule.
3. **Crowd submission** — users forward or screenshot an opportunity they saw;
   Gemini vision extracts structured details, and a human reviewer vets it
   before publication.

Matched opportunities reach users through saved searches and recurring email
alerts.

---

<<<<<<< HEAD
Early build. The database schema, authentication/role system, and
scraping scaffold are in place; the submission, review, and alert-sending
endpoints are still being implemented. 
=======
## Tech stack
>>>>>>> b53d923 (feat: Add backend completion spec endpoints + Flutter app (interests, browse, alerts, feedback))

| Layer | Technology |
|---|---|
| API | Go 1.26, chi router, pgx/v5, golang-jwt, httprate |
| Database | PostgreSQL 16 (Docker), goose migrations |
| Mobile / web | Flutter (Material 3), dio, flutter_secure_storage, image_picker |
| Vision / OCR | Google Gemini |
| Scraping | Apify (Jobberman actor) |
| Email | Resend (planned — Phase 1) |

---

## Quick start

<<<<<<< HEAD
TBD
=======
### Prerequisites

- Go 1.26+
- Flutter SDK
- Docker (for Postgres)
- [goose](https://pressly.github.io/goose/) migration tool
- A `.env` file at the repo root (see `.env.example`)

### 1. Database

```powershell
docker start scoutship-postgres-1     # or: docker compose up -d

cd C:\path\to\Scoutship
goose -dir internal/db/migrations postgres "postgres://scoutship:localdev@localhost:5432/scoutship?sslmode=disable" up
```

### 2. API server

```powershell
go run ./cmd/api
# → api listening on :8080
```

Verify: `Invoke-RestMethod http://localhost:8080/health` → `ok`

### 3. Flutter app

```powershell
cd scoutship
flutter pub get
flutter run -d chrome      # or -d windows
```

Full restart (not hot reload) is required whenever routes, `main.dart`, or new
files change.

### 4. Environment variables

| Variable | Required | Purpose |
|---|---|---|
| `DATABASE_URL` | ✅ | Postgres connection string |
| `JWT_SECRET` | ✅ | Session token signing |
| `GEMINI_API_KEY` | ✅ | Vision extraction (works with both legacy `AIza…` and new-format keys) |
| `APIFY_TOKEN` | Phase 2 | Jobberman scraping |
| `JOBBERMAN_ACTOR_URL` | Phase 2 | Apify actor run-sync endpoint |
| `MAIL_API_KEY` | Phase 1 | Resend API key |
| `MAIL_FROM_ADDRESS` | Phase 1 | Alert sender address |

---

## API surface

| Method | Path | Auth | Purpose |
|--------|------|------|---------|
| GET | `/health` | — | Health check |
| POST | `/auth/login` | — | Email-only login; creates user on first login; returns 24h JWT |
| GET | `/me` | user | Profile + interests |
| PATCH | `/me/interests` | user | Update interest types/fields (taxonomy-validated) |
| GET | `/postings` | — | Search (role, location, type, field, limit, cursor) |
| GET | `/postings/{id}` | — | Posting detail |
| POST | `/postings/{id}/repost` | `can_repost` | Repost |
| POST | `/submissions` | user | Submit text/screenshot (+ optional note) |
| GET / POST / PATCH / DELETE | `/saved-searches[/{id}]` | user / owner | Alert CRUD |
| POST | `/feedback` | user | Submit feedback |
| GET | `/admin/submissions` | reviewer+ | Review queue |
| POST | `/admin/submissions/{id}/approve` / `reject` | reviewer+ | Review actions |
| GET | `/admin/feedback` | reviewer+ | Feedback inbox |
| POST | `/admin/sources` | admin | Register data source |
| PATCH | `/admin/users/{id}/role` | admin | Role / repost permissions |

Authentication: `Authorization: Bearer <jwt>` on all authenticated routes.
CORS is enabled for `localhost:*` origins (Flutter web).

Full request/response details: [`docs/endpoints-consumption.md`](docs/endpoints-consumption.md).

---

## Project structure

```
Scoutship/
├── cmd/
│   ├── api/            # HTTP handlers, routes, rate limits
│   └── worker/         # Cron: scraping + alert dispatch
├── internal/
│   ├── alerts/         # Saved-search matching, pending alerts
│   ├── auth/           # JWT middleware, claims, context
│   ├── config/         # envconfig-based settings
│   ├── db/             # Connection + goose migrations
│   ├── feedback/       # Feedback domain
│   ├── interests/      # User interests domain
│   ├── phash/          # Perceptual hash (screenshot dedup)
│   ├── postings/       # Postings domain + search
│   ├── scrapers/       # Jobberman (Apify)
│   ├── submissions/    # Crowd submissions
│   ├── taxonomy/       # Fixed field/type vocabulary
│   └── vision/         # Gemini extraction client
└── docs/               # Specs, plans, reports

scoutship/              # Flutter app
└── lib/
    ├── main.dart       # Auth gate + routes
    ├── core/           # Theme, widgets, DI, API client, session
    ├── features/       # auth, interests, feedback
    ├── browse/         # model / data / viewmodel / view
    ├── submit/
    ├── alerts/
    └── home/           # Signed-in shell (sidebar / bottom nav)
```

Flutter follows an MVVM pattern per feature: **view** → **viewmodel**
(`ChangeNotifier`) → **data handler** → `ApiClient` (dio + JWT interceptor).
Views never call handlers; view models never touch dio directly.

---

## Testing

```powershell
# Go
go build ./...
go vet ./...
go test ./...                 # integration tests need Postgres running

# Flutter
cd scoutship
flutter analyze
flutter test
```

---

## Status & roadmap

| Area | Status |
|---|---|
| Auth (email-only), roles, JWT | ✅ Live |
| Crowd submission → review → publish pipeline | ✅ Live |
| User interests + Browse filtering/pagination | ✅ Live |
| Saved-search alerts CRUD | ✅ Live |
| Feedback | ✅ Live |
| Flutter app (all screens, responsive) | ✅ Live |
| Pipeline fixes (alert dedup, watermark, frequency) | 🔜 Phase 0 |
| Email alerts (Resend) | 🔜 Phase 1 |
| Jobberman ingestion (Apify) | 🔜 Phase 2 |
| Screenshot serving for reviewers | 🔜 Phase 3 |

Detailed plans and status: [`docs/BACKEND_STATUS_UPDATE.md`](docs/BACKEND_STATUS_UPDATE.md) ·
[`docs/API_COMPLETION_PLAN.md`](docs/API_COMPLETION_PLAN.md) ·
[`docs/BACKEND_COMPLETION_IMPLEMENTATION_REPORT.md`](docs/BACKEND_COMPLETION_IMPLEMENTATION_REPORT.md)

---

## Documentation

| Doc | Contents |
|---|---|
| [`docs/endpoints-consumption.md`](docs/endpoints-consumption.md) | Full API reference with request/response shapes |
| [`Learninng.md`](Learninng.md) | Flutter ↔ backend connection guide (MVVM, patterns, troubleshooting) |
| [`docs/API_COMPLETION_PLAN.md`](docs/API_COMPLETION_PLAN.md) | Phase 0–3 plan for remaining backend work |
| [`docs/BACKEND_STATUS_UPDATE.md`](docs/BACKEND_STATUS_UPDATE.md) | Current done/pending status + migration numbering rules |
| [`docs/AUTH_LOGIN_FIX_REPORT.md`](docs/AUTH_LOGIN_FIX_REPORT.md) | Auth post-mortem (why login was silent-failing) |
| [`docs/PR-crowd-submissions.md`](docs/PR-crowd-submissions.md) | Crowd-submission pipeline design |

---

## Known limitations

- **Ingestion has never run** — `APIFY_TOKEN` / `JOBBERMAN_ACTOR_URL` are unset, so the postings table is empty. Browse will show its empty state until Phase 2 lands.
- **Email alerts are not implemented** — the worker marks alert rows without sending (fixed in Phase 0), and no mail provider is wired (Phase 1).
- **`POST /auth/login` is not rate-limited** — recommended before enabling production email.
- **`POST /submissions` image upload** — works on all platforms (web reads the image as bytes via `XFile.readAsBytes()`).
>>>>>>> b53d923 (feat: Add backend completion spec endpoints + Flutter app (interests, browse, alerts, feedback))
