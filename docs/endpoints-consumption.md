# Endpoints Consumption

**Base URL:** `http://localhost:8080` (development)

All JSON request bodies use `Content-Type: application/json`. File uploads use `multipart/form-data`.

> **Auth model (current):** email-only. `POST /auth/login` takes an email, creates the user if it does not exist, and returns a JWT. There is **no** `/auth/signup`, `/auth/request-link`, or `/auth/verify`.

---

## CORS

Enabled for browser clients (Flutter web). The Go router allows:

- Origins: `http://localhost:*`, `https://localhost:*`
- Methods: `GET, POST, PUT, PATCH, DELETE, OPTIONS`
- Headers: `Accept, Authorization, Content-Type`
- Credentials: allowed

`POST` with a JSON body triggers an `OPTIONS` preflight, which the middleware answers. Desktop and mobile builds are unaffected.

---

## Public Endpoints (No Authentication Required)

### Health Check
**`GET /health`**

```
Request:  GET /health
Response: 200 "ok"
```

### Search Postings
**`GET /postings`**

Search approved postings by role and/or location.

```
Request:  GET /postings?role=engineering&location=lagos
Response: 200 [{ "id": 1, "title": "...", "company_name": "...", "location": "...", ... }]
```

Query parameters:
- `role` — substring match on title (optional)
- `location` — substring match on location (optional)

**Rate limit:** 100 requests / 15 minutes per IP.

### Log In (email only)
**`POST /auth/login`**

Authenticate with an email address. If the email is new, the server creates a user with `role = 'user'` and `can_repost = false`; otherwise it reuses the existing user. Returns a 24-hour JWT.

```
Request:
POST /auth/login
Content-Type: application/json

{ "email": "user@example.com" }

Response:
200 { "token": "<jwt>" }
400 "valid email required"
500 "could not create account" | "could not issue session"
```

No password, no confirmation step, no email verification. The address is stored so notifications can be sent later.

**Rate limit:** none currently implemented. (Recommended: 5 requests / 15 minutes per IP.)

---

## Authentication Header

Include the JWT returned by `/auth/login` on all authenticated requests:

```
Authorization: Bearer <jwt>
```

The Flutter `ApiClient` interceptor attaches this automatically and clears the stored session on a `401`.

---

## Authenticated Endpoints (Any Logged-In User)

### Submit an Opportunity
**`POST /submissions`**

Submit a job/internship opportunity as text, an image screenshot, or both. At least one of `text` or `image` is required.

```
Request:
POST /submissions
Content-Type: multipart/form-data

Form fields:
- text      (optional string)  — raw opportunity text
- image     (optional file)    — screenshot of the opportunity

Response:
201 { "id": 123, "status": "pending_review" }
409 { "duplicate_of": 45 }     // near-duplicate image hash
```

Behavior:
- If an image is provided, a perceptual hash is computed and checked against existing submissions. If a near-duplicate is found, returns `409` without calling Gemini.
- The image is saved to `./uploads/submissions/<uuid>.jpg`.
- If an image is provided and no `text` field, Gemini extracts structured fields; the `summary` is stored as `raw_text`. Gemini failure does not block the submission.
- If `text` is provided without an image, Gemini is not called and the text is stored directly as `raw_text`.
- The submission is always created with `status = 'pending_review'`.

**Rate limit:** 5 requests / 1 hour per **authenticated user** (not per IP).

### Save a Search
**`POST /saved-searches`**

Create a saved search for recurring email alerts.

```
Request:
POST /saved-searches
Content-Type: application/json

{
  "role_query": "engineer",
  "location_query": "lagos",
  "skill_tags": ["go"],
  "deadline_window_days": 30,
  "frequency": "daily"
}

Response:
201 { "id": 456 }
```

**Rate limit:** 20 requests / 1 hour per **authenticated user**.

### Repost a Posting
**`POST /postings/{id}/repost`**

Bump a posting back into circulation. Requires the `can_repost` flag on your account.

```
Request:
POST /postings/789/repost
Content-Type: application/json

{}

Response:
200 { "id": 789, "reposted_by": 42, "reposted": true }
```

---

## Reviewer or Admin Endpoints

### List Pending Submissions
**`GET /admin/submissions`**

Review queue — submissions awaiting review, oldest first. Includes `image_path` so the review UI can render the original screenshot.

```
Request:  GET /admin/submissions?limit=50
Response: 200 [{ "id": 1, "submitted_by_user_id": 7, "raw_text": "...", "image_path": "...", "parsed_fields": {...}, "status": "pending_review", "created_at": "..." }]
```

Query parameter:
- `limit` — 1 to 500 (default 100)

### Approve a Submission
**`POST /admin/submissions/{id}/approve`**

Approve a pending submission, publish it as a posting, and stamp the reviewer. Optional reviewer override of taxonomy fields.

```
Request:
POST /admin/submissions/1/approve
Content-Type: application/json

{
  "field": "software_engineering",        // optional override
  "opportunity_type": "internship"        // optional override
}

Response:
200 { "posting_id": 101 }
200 { "posting_id": 55, "note": "merged with existing posting" }  // fingerprint matched
```

### Reject a Submission
**`POST /admin/submissions/{id}/reject`**

```
Request:
POST /admin/submissions/1/reject
Content-Type: application/json

{}

Response:
200 { "status": "rejected" }
```

---

## Admin-Only Endpoints

### Create a Source
**`POST /admin/sources`**

```
Request:
POST /admin/sources
Content-Type: application/json

{
  "name": "MyJobMag",
  "source_type": "aggregator_scrape",
  "config": {},
  "is_active": true
}

Response:
201 { "id": 2 }
```

Valid `source_type` values: `aggregator_scrape`, `monitored_channel`, `crowd_submission`.

### Update a User's Role
**`PATCH /admin/users/{id}/role`**

Change a user's role and/or repost permission. Cannot demote the last admin.

```
Request:
PATCH /admin/users/3/role
Content-Type: application/json

{
  "role": "reviewer",
  "can_repost": true
}

Response:
200 { "id": 3, "role": "reviewer" }
```

Valid `role` values: `user`, `reviewer`, `admin`.

---

## Rate Limits Summary (as implemented)

| Endpoint | Limit | Window | Keyed by |
|----------|-------|--------|----------|
| `GET /postings` | 100 | 15 min | IP |
| `POST /auth/login` | — | — | *(not implemented)* |
| `POST /submissions` | 5 | 1 hour | Authenticated user ID |
| `POST /saved-searches` | 20 | 1 hour | Authenticated user ID |

---

## How the Flutter app consumes these

| Endpoint | Flutter caller | Screen |
|----------|----------------|--------|
| `POST /auth/login` | `AuthHandlerImpl.login()` | `LoginScreen` → navigates to `/home` |
| `GET /postings` | `BrowseHandler.search()` | `BrowseScreen` |
| `POST /submissions` | `SubmitHandler.submit()` | `SubmitScreen` |
| `POST /saved-searches` | `AlertsHandler.create()` | `AlertsScreen` |

Admin endpoints are not wired into the app yet.

---

## Database Migrations

Run these against Postgres in order (in `internal/db/migrations/`):

- `0001_init.up.sql` — core tables
- `0002_roles_and_review.up.sql` — roles, repost, image_phash
- `0003_fix_submission_status.up.sql` — submission statuses
- `0004_submission_image_path.up.sql` — submission image path
- `0005_submission_parsed_fields.up.sql` — submission parsed fields
- `0006_magic_links.up.sql` — magic-link table *(now historical; dropped by 0010)*
- `0007_taxonomy.up.sql` — taxonomy columns on users/postings
- `0008_user_password.up.sql` — password column *(historical; removed by 0011)*
- `0009_password_hash.up.sql` — rename password → password_hash *(historical)*
- `0010_drop_magic_links.up.sql` — drop magic_links
- `0011_remove_password.up.sql` — drop password_hash (email-only auth)

Run with:

```powershell
goose -dir internal/db/migrations postgres "postgres://scoutship:localdev@localhost:5432/scoutship?sslmode=disable" up
```

---

## Endpoint Quick Reference

| Method | Path | Auth | Purpose |
|--------|------|------|---------|
| GET | `/health` | none | Health check |
| GET | `/postings` | none | Search postings |
| POST | `/auth/login` | none | Email-only login, get JWT (creates user if new) |
| POST | `/submissions` | any user | Submit opportunity (text/image) |
| POST | `/saved-searches` | any user | Save a search |
| POST | `/postings/{id}/repost` | can_repost flag | Repost a posting |
| GET | `/admin/submissions` | reviewer/admin | List pending submissions |
| POST | `/admin/submissions/{id}/approve` | reviewer/admin | Approve + publish posting |
| POST | `/admin/submissions/{id}/reject` | reviewer/admin | Reject submission |
| POST | `/admin/sources` | admin | Create source |
| PATCH | `/admin/users/{id}/role` | admin | Update user role |
