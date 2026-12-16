# Scoutship — AI Handover / Working Memory

> **For the receiving AI:** Read this whole file before touching code. It is the
> project's working memory: current state, decisions already made, things that
> are deliberately the way they are, known bugs, and the exact next task.
> Do not re-litigate settled decisions (especially authentication). Verify
> claims against the repo and the running database instead of trusting this
> document blindly — it was written on **2026-12-11**.

---

## 0. TL;DR

- Project: **Scoutship**, a Flutter app + Go API + PostgreSQL backend that
  aggregates internships/jobs/graduate programmes (scraping + crowd
  submissions with human review) and sends saved-search email alerts.
- Repo root: `C:\Users\samue\Scoutship`
- Branch: `main` — HEAD is `4302ef7 feat: resolved Dio issues 404 403 and api for reviewers`
- Working tree is **clean except one uncommitted file**:
  `internal/vision/gemini.go` (Gemini model name bumped — see §11).
- All checks were green on 2026-12-11:
  - `go build ./...`, `go vet ./...`, `go test ./...`
  - `flutter analyze` (0 issues), `flutter test` (4/4)
- Auth is **email-only** (no password, no magic link). Login upserts a user and
  returns a 24h JWT.
- Roles: `user`, `reviewer`, `admin`.
- One admin exists: **`saim@example.com` (user id 31)**. Every other account is
  `role = user`.
- Admin/reviewer feature set is **mostly built**: review queue, users & roles,
  delete user, and role-gated tabs.
- The **one requested feature not yet implemented is the sidebar Logout button**
  (full implementation plan in §9). A "delete user" button *is* already
  implemented (§8).
- Two pending crowd submissions exist; **zero postings** (ingestion has never
  run); zero pending alerts.

---

## 1. Product in one paragraph

Opportunity information in Nigeria circulates informally (Instagram posts,
LinkedIn shares, WhatsApp/Telegram forwards) faster than it reaches job boards,
so candidates miss deadlines or see roles meant for another market. Scoutship
combines three sourcing layers — aggregator scraping (Jobberman via Apify),
monitored channels, and crowd submissions — with a human review layer. Gemini
vision extracts structured fields from submitted screenshots; a reviewer
approves or rejects; approval publishes a posting. Users save searches and get
matched alerts by email.

---

## 2. Tech stack

| Layer | Technology |
|---|---|
| API | Go 1.26, chi v5, pgx/v5, golang-jwt v5, go-chi/httprate |
| DB | PostgreSQL 16 in Docker, goose migrations |
| Worker | Go, robfig/cron |
| Mobile/web | Flutter 3.35.7 / Dart 3.9.2, Material 3, dio, flutter_secure_storage, image_picker |
| Vision | Google Gemini (`internal/vision`) |
| Scraping | Apify (Jobberman actor) |
| Email | Resend — **not implemented yet** (worker logs only) |

Go module: `github.com/SaiCanCode/scoutship`

---

## 3. Repository layout

```
Scoutship/
├── cmd/
│   ├── api/                 # HTTP server, routes, handlers, integration tests
│   └── worker/              # cron: scrape + alert dispatch (email is a TODO)
├── internal/
│   ├── alerts/              # saved-search matching, pending alerts
│   ├── auth/                # JWT middleware, claims, role/repost guards
│   ├── config/              # envconfig struct
│   ├── db/                  # pool + migrations + seed.sql
│   ├── feedback/
│   ├── interests/
│   ├── phash/               # perceptual hash for screenshot dedup
│   ├── postings/
│   ├── scrapers/jobberman/
│   ├── submissions/
│   ├── taxonomy/            # fixed opportunity types + fields
│   └── vision/              # Gemini extraction
├── docs/                    # reports/plans/handover (tracked in git)
├── scoutship/               # Flutter app
│   ├── lib/
│   │   ├── main.dart
│   │   ├── core/            # api client, DI, session, theme, widgets
│   │   ├── features/        # auth, interests, feedback  <-- note mixed layout
│   │   ├── browse/ submit/ alerts/ admin/ home/
│   └── test/                # login_test.dart, widget_test.dart
├── docker-compose.yml       # Postgres only
├── .env / .env.example
├── README.md                # ⚠ contains unresolved merge-conflict markers (§11)
├── Learninng.md
└── go.mod
```

**Known inconsistency:** Flutter features are split between `lib/features/<x>/`
(auth, interests, feedback) and `lib/<x>/` (browse, submit, alerts, admin,
home). This is the current state; do not "fix" it wholesale unless asked.

---

## 4. Environment & how to run (Windows / PowerShell)

### Prerequisites present on this machine
- Go: `C:\Program Files\Go\bin\go.exe` — `go1.26.3 windows/amd64`
- Goose: `C:\Users\samue\go\bin\goose.exe`
- Docker: `C:\Program Files\Docker\Docker\resources\bin\docker.exe`
- Flutter: `C:\flutter\flutter\bin\flutter` (not on PATH by default)

### Postgres
Container: **`scoutship-postgres-1`**, database `scoutship`, user `scoutship`,
password `localdev`, port 5432.

```powershell
docker start scoutship-postgres-1        # or: docker compose up -d
docker exec scoutship-postgres-1 psql -U scoutship -d scoutship -c "SELECT 1;"
```

`psql` is **not** installed on the host PATH — always go through `docker exec`.

### Migrations
```powershell
cd C:\Users\samue\Scoutship
goose -dir internal/db/migrations postgres "postgres://scoutship:localdev@localhost:5432/scoutship?sslmode=disable" up
goose -dir internal/db/migrations postgres "postgres://scoutship:localdev@localhost:5432/scoutship?sslmode=disable" status
```

### API
```powershell
cd C:\Users\samue\Scoutship
go run ./cmd/api
# listens on hardcoded :8080
Invoke-RestMethod http://localhost:8080/health   # -> ok
```

### Worker
```powershell
go run ./cmd/worker
# scrape: daily 06:00; dispatch: every 30 min
```

### Flutter
```powershell
$env:PATH = "C:\flutter\flutter\bin;" + $env:PATH
cd C:\Users\samue\Scoutship\scoutship
flutter pub get
flutter run -d chrome      # or -d windows
```

**Important:** hot reload does **not** pick up new routes/files/`main.dart`
changes. Stop with `q` and run again for new files or route changes.

### PowerShell gotchas
- `cd X && $var = ...` is invalid. Put assignments on separate lines or use `;`.
- Use `$env:PATH = ...` per shell invocation; it does not persist between
  separate tool calls unless set again.
- Pipe long output through `Select-Object -Last N`.

---

## 5. Current database state (as of 2026-12-11)

Migration version applied: **18**. Applied versions: `0`–`11`, `15`–`18`.

| Data | Value |
|---|---|
| Users | 12 total |
| Admin | `saim@example.com` → id `31`, role `admin`, `can_repost=false` |
| Everyone else | `role=user`, `can_repost=false` |
| Submissions | 2, both `pending_review` |
| Postings | **0** |
| Pending alerts | 0 |

Config secrets live in `.env` (gitignored). `.env.example` contains only empty
placeholders for `APIFY_TOKEN`, `JOBberman...`, `MAIL_API_KEY`, `JWT_SECRET`,
`GEMINI_API_KEY`.

> Note: `config.Load()` marks `DATABASE_URL`, `APIFY_TOKEN`,
> `JOBBERMAN_ACTOR_URL`, `MAIL_API_KEY`, `JWT_SECRET`, `GEMINI_API_KEY` as
> `required:"true"`. The API will fail to start if any are empty, even though
> scraping/mail are not implemented yet.

---

## 6. Authentication & authorization (settled — do not redesign)

### Login flow
`POST /auth/login` with `{"email": "..."}`:
1. Trims email, requires non-empty and contains `@` (server-side is loose).
2. `INSERT ... ON CONFLICT (email) DO UPDATE` — first login creates the user
   with `role='user'`, `can_repost=false`.
3. Issues HS256 JWT with `uid`, `role`, `can_repost`, 24h TTL.
4. Returns `{"token": "..."}`.

No password, no signup, no magic link. Password columns were removed in
migration `0011`. Do not reintroduce them.

### Token use
- Flutter stores JWT in `flutter_secure_storage` (`SessionStore`, key
  `scoutship_jwt`).
- `ApiClient` attaches `Authorization: Bearer <token>` on every request.
- On any `401`, the dio interceptor calls `SessionStore.clear()`.
- Session gate in `main.dart` is a `FutureBuilder` on `SessionStore.isLoggedIn`.

### Role model
- `user` — normal app.
- `reviewer` — review queue + review actions.
- `admin` — everything, plus users/roles/sources.

Backend guards:
- `authn.Middleware` — validates JWT.
- `auth.RequireRole(auth.RoleReviewer, auth.RoleAdmin)` — reviewer group.
- `auth.RequireRole(auth.RoleAdmin)` — admin group.
- `auth.RequireRepost` — `can_repost` claim.

**Critical nuance:** role and `can_repost` are baked into the JWT for 24h.
- The Flutter UI fetches `GET /me` on `HomeScreen` init, so *visible tabs* can
  update from the DB without re-login.
- But **API authorization still uses the JWT claim**, so a user promoted to
  reviewer will see the Review tab yet get `403` from admin endpoints until they
  log in again. Always tell the user to re-login after a role change.
- Deleting a user does **not** revoke their existing JWT; it stays valid until
  expiry (writes may then fail on FK/row-not-found).

### First-admin bootstrap
Email-only login can only create `role='user'`, so the first admin must be
promoted manually:

```powershell
docker exec scoutship-postgres-1 psql -U scoutship -d scoutship -c "UPDATE users SET role='admin' WHERE email='<email>' RETURNING id, email, role;"
```

This was already done for `saim@example.com`. There is no
`BOOTSTRAP_ADMIN_EMAIL` env feature. If a fresh database is created, this
manual step is required again.

---

## 7. API surface (authoritative: `cmd/api/main.go`)

Public:
| Method | Path | Notes |
|---|---|---|
| GET | `/health` | returns `ok` |
| POST | `/auth/login` | email-only, 24h JWT. **No rate limit.** |
| GET | `/postings` | search; 100 requests / 15 min per IP |
| GET | `/postings/{id}` | detail |

Authenticated (`authn.Middleware`):
| Method | Path | Notes |
|---|---|---|
| GET | `/me` | id, email, role, can_repost, interests |
| PATCH | `/me/interests` | taxonomy-validated arrays |
| POST | `/submissions` | multipart: `text`, optional `image`, optional `note`; 5/hour per IP |
| POST/GET/PATCH/DELETE | `/saved-searches[/{id}]` | 20/h create, 60/h list, 20/h patch/delete |
| POST | `/postings/{id}/repost` | requires `can_repost` |
| POST | `/feedback` | 10/day per IP |

Reviewer+ (`RequireRole(reviewer, admin)`):
| Method | Path | Notes |
|---|---|---|
| GET | `/admin/submissions?limit=` | pending queue, oldest first; limit 1–500 default 100 |
| POST | `/admin/submissions/{id}/approve` | optional body `{field, opportunity_type}`; creates/merges posting |
| POST | `/admin/submissions/{id}/reject` | marks rejected |
| GET | `/admin/feedback` | feedback inbox |

Admin only (`RequireRole(admin)`):
| Method | Path | Notes |
|---|---|---|
| GET | `/admin/users?limit=` | user directory; limit 1–500 default 500; no cursor |
| PATCH | `/admin/users/{id}/role` | body `{role, can_repost?}`; cannot demote last admin (409) |
| DELETE | `/admin/users/{id}` | detaches history, cascades ownership rows, cannot delete last admin (409), 404 if missing |
| POST | `/admin/sources` | register a data source |

`GET /postings` query params: `role`, `location`, `skill_tags` (comma-separated),
`type`, `field`, `limit` (1–100, default 20), `cursor`; keyset cursor is
`base64(created_at|id)` and the next cursor is returned in **`X-Next-Cursor`**.

CORS: only `http://localhost:*` and `https://localhost:*` origins.

There is **no** `GET /admin/submissions/{id}/image`, **no** `GET /admin/sources`,
and no posting-detail UI yet.

---

## 8. What is built (be accurate; don't rebuild)

### Backend
- Email-only auth, JWT middleware, roles, repost guard.
- Crowd submissions with phash near-duplicate detection, image storage, Gemini
  extraction, reviewer approval/rejection, posting creation/merge.
- Interests profile + taxonomy validation.
- Browse search with filters + keyset pagination.
- Saved-search CRUD.
- Feedback create/list.
- Admin: list pending submissions, approve, reject, list feedback, create source,
  list users, update role, delete user.
- 14+ integration tests in `cmd/api/*_test.go`; they create/drop a
  `scoutship_test` database on each run.

### Flutter
- Email-only login with strict client format validation
  (`LoginViewModel._isValidEmail`).
- Responsive shell `ScoutScaffold`: sidebar ≥600px, bottom nav on mobile.
- Teal theme (`AppTheme.primary = 0xFF0F766E`), `AppCard`, `PillBadge`.
- Tabs: Browse, Submit, Alerts, Feedback.
- Role-gated tabs in `HomeScreen`: Review (reviewer/admin), Users (admin).
- **Review queue** (`lib/admin/view/review_screen.dart`): cards show extracted
  title/company/location, submitter note, screenshot path; Approve/Reject with
  confirmation on reject; refetches after action.
- **Users & roles** (`lib/admin/view/users_screen.dart`): list users, role
  chips, `can_repost` switch, Save; **delete-user icon button with confirmation**.
- Browse, Submit (text and/or image, note), Alerts CRUD, Feedback all wired.
- 4 Flutter tests: app builds; successful login; invalid email; connection error.

### Delete user — already done (do not re-add)
- Backend `cmd/api/handlers_admin_users.go` → `handleDeleteUser`,
  route `DELETE /admin/users/{id}`, tests in `handlers_admin_users_test.go`.
- Flutter `AdminHandler.deleteUser`, `UsersViewModel.deleteUser`,
  delete icon + confirm dialog in `users_screen.dart`.

---

## 9. IMMEDIATE PENDING TASK — sidebar Logout button (+ test)

This was planned but **never implemented**. Confirm the current state first
(there is no `logout` method in `AuthHandler`, no `/login` route in `main.dart`,
and `ScoutScaffold` still hardcodes `you@example.com`).

### Step 1 — `lib/features/auth/data/auth_handler.dart`
```dart
abstract class AuthHandler {
  Future<void> login(String email);
  Future<bool> isLoggedIn();
  Future<void> logout();          // ADD
}

// AuthHandlerImpl:
@override
Future<void> logout() => _api.session.clear();

// MockAuthHandler:
@override
Future<void> logout() async {}
```
Update `_FakeAuthHandler` in `test/login_test.dart` too (it `implements
AuthHandler`).

### Step 2 — `lib/core/widgets/scout_scaffold.dart`
Add required `userEmail` and `onLogout` params. Replace the hardcoded footer:
```dart
Padding(
  padding: const EdgeInsets.all(20),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(userEmail, ...),
      const SizedBox(height: 8),
      SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          key: const Key('logout_button'),
          onPressed: onLogout,
          icon: const Icon(Icons.logout, size: 18),
          label: const Text('Log out'),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppTheme.error,
            side: const BorderSide(color: AppTheme.error),
          ),
        ),
      ),
    ],
  ),
),
```
Desktop sidebar only, per the user's explicit request. Mobile bottom nav does not
get logout in this pass.

### Step 3 — `lib/main.dart`
Add the missing route so logout has somewhere to go:
```dart
routes: {
  '/home': (context) => HomeScreen(di: di),
  '/login': (context) =>
      LoginScreen(viewModel: LoginViewModel(di.authHandler)),   // ADD
  '/interests': (context) => InterestsScreen(di: di),
  '/feedback': (context) => FeedbackScreen(di: di),
},
```

### Step 4 — `lib/home/home_screen.dart`
- Store `_email` alongside `_role` from the existing `getMe()` call:
  ```dart
  String _email = '';
  // in _loadRole():
  setState(() { _role = me.role; _email = me.email; });
  ```
- Pass to the scaffold: `userEmail: _email`, `onLogout: _logout`.
- Implement:
  ```dart
  Future<void> _logout() async {
    await widget.di.sessionStore.clear();
    if (!mounted) return;
    Navigator.of(context).pushNamedAndRemoveUntil('/login', (_) => false);
  }
  ```

### Step 5 — `test/logout_test.dart` (requested by the user: "go on")
Two tests:
1. **ScoutScaffold widget test** — set a desktop surface size (e.g. 1400×900 via
   `tester.view.physicalSize` + `devicePixelRatio`), pump with
   `userEmail: 'you@example.com'` and an `onLogout` flag, assert the email is
   shown, tap `Key('logout_button')`, assert callback fired.
2. **Full flow regression test** — pump real `HomeScreen` inside a
   `MaterialApp` with `/login`. Requires:
   - **Secure-storage channel mock** via
     `TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger` so
     `SessionStore.clear()` doesn't throw `MissingPluginException`; keep a log to
     assert `clear()` was actually called.
   - **Fake dio `HttpClientAdapter`** on `di.apiClient.dio.httpClientAdapter`
     answering by path: `/me` → minimal profile, `/postings` → `[]`,
     `/saved-searches` → `[]`. Otherwise `pumpAndSettle` stalls on real sockets.
   Then tap logout → `pumpAndSettle` → expect the LoginScreen text
   (`Find opportunities first`) and expect home content gone.

### Verification after implementing
```powershell
cd C:\Users\samue\Scoutship
go build ./... ; go vet ./... ; go test ./...
$env:PATH = "C:\flutter\flutter\bin;" + $env:PATH
cd scoutship
flutter analyze
flutter test
```
All must stay green before you call it done.

---

## 10. Known bugs / gaps (verified)

| Area | Issue |
|---|---|
| README | Contains **unresolved merge-conflict markers** (`<<<<<<< HEAD`, `=======`, `>>>>>>> b53d923`). It renders badly. Clean it up. |
| Docs | `AUTH_LOGIN_FIX_REPORT.md` etc. were deleted/re-added across commits; `docs/` is tracked but `.gitignore` has a malformed `docs /` line. Don't rely on ignore behaviour. |
| Login | `POST /auth/login` has **no rate limit**. |
| Emails | `users.email` is `TEXT UNIQUE` and case-sensitive, so `SAM@GMAIL.COM` and `SAM@gmail.com` are distinct users. |
| Worker | ~~`dispatchJob` marks `sent_at` without sending~~ **Fixed.** Dispatch now refuses to mark anything sent without a mailer; failures back off and dead-letter at 5. Still **no Mailer implementation** — that is Phase 1. |
| Alerts | ~~no unique constraint; `last_alerted_at` never written; frequency ignored~~ **Fixed (Phase 0, closed).** `0021` adds the unique constraint, `0022` adds delivery state and `last_digest_at`; watermark, frequency, deadline window and paused are all enforced. |
| Ingestion | Apify never run against the real actor; `postings` holds 12 seeded rows, not scraped ones. The normalizer no longer drops deadline/posted date/location type/opportunity type and strips HTML. |
| Vision | Model constant was bumped to `gemini-3.8-flash` in the working tree — **uncommitted and unverified**. Check the real available model before shipping. |
| Screenshots | ~~no HTTP endpoint to serve the image~~ **Fixed:** `GET /admin/submissions/{id}/image` exists with a `filepath.Rel` + `..` traversal guard, and the review screen renders it. |
| Post-delete JWT | Deleted user's token remains valid until expiry; FK-dependent writes fail. No revocation list. |
| API port | Hardcoded `:8080`. Flutter `ApiClient.baseUrl` hardcodes `http://localhost:8080`. Android emulator would need `10.0.2.2`. |
| Tests | `setUpTestSchema` uses a **hardcoded migration filename list** in `cmd/api/handlers_integration_test.go`. Any new migration must be appended there or tests won't see the schema change. |
| Flutter deps | Running `flutter analyze` can trigger `pub get` and rewrite `pubspec.lock`. If that happens unintentionally, `git checkout -- scoutship/pubspec.lock`. |
| Shader test crash | A corrupted `ink_sparkle.frag` once failed widget tests; `flutter clean` fixed it. Try that before deep debugging. |

---

## 11. Uncommitted change

`internal/vision/gemini.go`:
```go
// was: model = "gemini-2.0-flash"
model = "gemini-3.8-flash"
```
Comment claims Google retired the old dated Flash model (404). This has **not
been verified against the live Gemini API** and the exact model id may be wrong.
Before committing: make one real extraction call (or `curl` the model list) and
confirm the id is valid, or revert.

Also confirm whether this change is wanted at all — it is the only dirty file.

---

## 12. Database / migration rules (important)

- Migration files live in `internal/db/migrations/`, format
  `NNNN_name.up.sql` (no `.down` files in this repo).
- Current highest file/version: **`0018_saved_search_created_at.up.sql`**.
- Numbers **`0012`–`0014` are permanently skipped**. Goose will not apply a
  newly added lower number because the DB version is already 18.
- **Next new migration must be `0019_...` or higher.** Never edit/renumber an
  applied migration.
- The integration-test harness must be updated to load any new migration (see
  §10).
- `internal/db/seed.sql` inserts source id 1 = Jobberman; the worker hardcodes
  `SourceID: 1`. Keep it stable.

Key schema notes:
- `submissions.status` CHECK: `pending_review | approved | rejected`.
- `submissions.raw_text` is `NOT NULL`; image-only submissions with failed
  vision get a placeholder string.
- Posting nullable columns (`location_type`, `description`) are pointer types in
  Go; `skill_tags` nil is normalized to `[]string{}` to avoid a
  `cardinality(NULL)` filter bug.
- Deleting a user: history rows (`submissions.submitted_by_user_id`,
  `submissions.reviewed_by`, `postings.reposted_by`) are set NULL; ownership
  rows (`saved_searches`, `feedback`, dependent `pending_alerts`) are deleted;
  last admin is protected.

---

## 13. Flutter architecture (follow it)

Per feature: **view → viewmodel (`ChangeNotifier`) → data handler → `ApiClient`
(dio)**.

- Views never call dio or handlers directly.
- ViewModels never call dio directly.
- `InjectionContainer` (singleton) constructs `SessionStore`, `ApiClient`, and
  all handlers (`authHandler`, `interestsHandler`, `feedbackHandler`,
  `adminHandler`, `submitHandler`, `browseHandler`, `alertsHandler`).
- Add new handlers in `lib/core/di/injection_container.dart`.
- `HomeScreen` owns tab viewmodels and disposes them.
- Use `AppTheme` tokens, `AppCard`, `PillBadge`; avoid raw Material defaults.
- Layouts must be responsive: sidebar at ≥600px; two-column desktop forms where
  appropriate; no stretched-mobile layouts.
- Image upload uses `XFile.readAsBytes()` + `MultipartFile.fromBytes` (web-safe).
  Do not use `dart:io File`.

Admin models: `lib/admin/model/admin_models.dart` (`AdminSubmission`,
`AdminUser`). Handler: `lib/admin/data/admin_handler.dart`. ViewModels:
`review_view_model.dart`, `users_view_model.dart`.

---

## 14. Testing & definition of done

Before declaring any task complete:

```powershell
cd C:\Users\samue\Scoutship
go build ./...
go vet ./...
go test ./...            # integration tests need Docker Postgres running

$env:PATH = "C:\flutter\flutter\bin;" + $env:PATH
cd scoutship
flutter analyze          # must print "No issues found!"
flutter test             # must end "All tests passed!"
```

Go integration tests drop/recreate `scoutship_test`; they skip if they cannot
connect. They need permission to connect to the `postgres` maintenance database
as the same user.

**Working style the user expects:**
- Write code to files; don't just paste snippets in chat.
- After changes, verify on disk and report the actual command results.
- Don't claim something works if it wasn't run.
- Keep UI premium and responsive; screenshots matter to this user.
- Do not reintroduce passwords, magic links, or token-copying flows.
- Migrations: `0019+`.
- Before committing, re-check secrets: `.env`, `secrets/*`, `uploads/` must stay
  untracked; no hardcoded keys.

---

## 15. Ordered next steps

1. **Implement logout** exactly as §9, including the widget/flow tests.
2. **Fix README conflict markers** (§10).
3. Re-run the full green gate; commit the logout work.
4. Decide on the Gemini model bump (§11) — verify or revert; commit separately.
5. Add `GET /admin/submissions/{id}/image` with a path-traversal guard and show
   the screenshot in the review queue.
6. Add `POST /auth/login` rate limiting (Phase 0).
7. ~~Pipeline Phase 0: alert dedup, watermark, frequency, mark-sent-only-on-success.~~ **Done** — see `docs/PROJECT_STATUS_REPORT.md` v1.2. Remaining: a real Mailer.
8. Phase 1 (Resend) and Phase 2 (Jobberman ingestion). Only then will Browse
   show real data.

Reference plans already in `docs/`:
- `BACKEND_STATUS_UPDATE.md` — canonical done/pending list and migration rules.
- `API_COMPLETION_PLAN.md` — Phases 0–2 pipeline scope.
- `BACKEND_COMPLETION_IMPLEMENTATION_REPORT.md` — completion-spec report.
- `endpoints-consumption.md` — request/response details.
- `IMPLEMENTATION_REPORT.md`, `PIPELINE_REVIEW_DOCUMENT.md`, `PR-*.md`.

---

## 16. Key file map

| Concern | File(s) |
|---|---|
| Routes, login, rate limits | `cmd/api/main.go` |
| Submission submit/review/publish | `cmd/api/handlers_submissions.go` |
| Admin users list/role/delete | `cmd/api/handlers_admin_users.go` |
| Saved search CRUD, source, role update | `cmd/api/handlers_crud.go` |
| Postings search/detail | `cmd/api/handlers_postings.go` |
| Interests/profile | `cmd/api/handlers_interests.go` |
| Feedback | `cmd/api/handlers_feedback.go` |
| JWT + role guards | `internal/auth/{claims,middleware,context}.go` |
| Config/env requirements | `internal/config/config.go` |
| Migrations | `internal/db/migrations/0001`–`0011`, `0015`–`0018` |
| Worker cron + lost-alert bug | `cmd/worker/main.go` |
| Gemini extraction | `internal/vision/gemini.go` |
| Auth/session/DI | `scoutship/lib/{main.dart,core/di,core/api,core/session}` |
| Shell + sidebar | `scoutship/lib/core/widgets/scout_scaffold.dart` |
| Role-gated tabs | `scoutship/lib/home/home_screen.dart` |
| Review queue | `scoutship/lib/admin/**` |
| Theme/widgets | `scoutship/lib/core/theme/app_theme.dart`, `core/widgets/*` |

---

## 17. Open decisions for the user

- Should logout also appear in the mobile layout (AppBar action), or desktop
  sidebar only? Current plan: desktop only.
- Should deleted users' JWTs be revoked immediately (short TTL or DB check), or
  is 24h expiry acceptable?
- Should the Gemini model bump be kept? Needs a live verification call.
- Is the mixed `lib/features/` vs `lib/<feature>/` layout acceptable long-term?
- Before any production mail: verified Resend domain and a login rate limit.
