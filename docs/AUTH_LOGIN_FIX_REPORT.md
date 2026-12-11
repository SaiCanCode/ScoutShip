# Auth & Login Fix — Post-Mortem Report

**Date:** 7 December 2026
**Scope:** Scoutship Flutter app (`scoutship/`) + Go API (`cmd/api/`)
**Status:** Resolved and verified

---

## 1. TL;DR

The login button did nothing because **the Flutter UI was never listening to the view model**, and because **nothing navigated away from the login screen on success**. The backend was working the entire time — it was returning `200` with a valid JWT.

Three bugs, all in Flutter:

1. `LoginScreen` was a `StatelessWidget` that never subscribed to the `LoginViewModel` (`ChangeNotifier`), so `notifyListeners()` rebuilt nothing.
2. There was no navigation after a successful login, so success looked identical to failure.
3. Browse / Submit / Alerts had the same "deaf widget" bug, so even a successful login would have led to screens that never update.

All three are fixed, and the fix is covered by a widget test that fails if it regresses.

---

## 2. Symptom

> Type an email → press **Get Started** → nothing happens. No spinner, no error, no screen change.

Earlier attempts made it worse by adding a Create Account form, password confirmation, and duplicate-email errors — but the underlying UI never updated, so every variant looked broken in exactly the same way.

---

## 3. Root causes

### Cause 1 — The view model was never listened to

The state layer was correct. `LoginViewModel` extended `ChangeNotifier` and called `notifyListeners()` on every state change. But the screen was a `StatelessWidget` that just read `viewModel.loading` and `viewModel.error` once, during its only build:

```dart
// BEFORE — login_screen.dart
class LoginScreen extends StatelessWidget {
  final LoginViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    ...
    if (viewModel.error != null) Text(viewModel.error!), // never rebuilds
    ElevatedButton(
      onPressed: viewModel.loading ? null : viewModel.login,
      ...
    )
  }
}
```

Because nothing subscribed to the notifier:

- the loading spinner never appeared,
- the error string never rendered,
- the button never disabled,
- and `setEmail` produced no visible state either.

In other words, **the app sent the request, saved the token, and then showed no evidence of either.**

### Cause 2 — No navigation on success

`LoginViewModel.login()` returned `Future<void>` and the button called it directly:

```dart
onPressed: viewModel.loading ? null : viewModel.login,
```

There was no `then`, no `await`, no navigation. Even a `200 OK` + saved JWT left the user on the same screen. A successful login was indistinguishable from a failed one.

### Cause 3 — The same bug in every feature screen

`BrowseScreen`, `SubmitScreen` and `AlertsScreen` were all `StatelessWidget`s reading from `ChangeNotifier`s without listening. So lists would never appear, loading states would never show, and errors would never render. Fixing only the login screen would have moved the "nothing happens" complaint one screen to the right.

### Cause 4 (secondary) — stale/orphaned auth code

Two copies of the auth layer existed on disk:

- `lib/auth/` (old magic-link leftovers), imported by nothing;
- `lib/features/auth/` (the wired one).

They also carried a dead `auth_request.dart` model. `flutter analyze` passed because the orphans were self-contained, but they made the codebase confusing to reason about. They have been removed.

---

## 4. What was fixed

### Flutter

| File | Change |
|---|---|
| `lib/features/auth/viewmodel/login_view_model.dart` | `login()` now returns `Future<bool>`; validates the email; maps `DioException`s to human-readable messages instead of dumping `e.toString()`. |
| `lib/features/auth/view/login_screen.dart` | Converted to `StatefulWidget`; wrapped in `ListenableBuilder(listenable: viewModel)` so loading/error/button states actually render; awaits `login()` and calls `Navigator.pushReplacementNamed('/home')` on success; email controller preserved across rebuilds. |
| `lib/browse/view/browse_screen.dart` | `StatefulWidget`; wrapped in `ListenableBuilder`; loads the default listing on first open via `addPostFrameCallback`; empty state added. |
| `lib/submit/view/submit_screen.dart` | Wrapped body in `ListenableBuilder`; cross-platform filename display. |
| `lib/alerts/view/alerts_screen.dart` | Wrapped body in `ListenableBuilder`. |
| `lib/main.dart` | Added the `/home` route; removed stale submit/browse/alerts routes that duplicated view-model construction. |
| `lib/auth/`, `lib/features/auth/model/auth_request.dart` | Deleted as dead code. |

### Backend

| File | Change |
|---|---|
| `cmd/api/main.go` | `POST /auth/login` is now email-only: trims/validates the email, upserts the user, returns `200 {"token": "<jwt>"}`. Signup handler removed. CORS middleware added. |
| `internal/db/migrations/0011_remove_password.up.sql` | Drops `password_hash`; the email-only system needs no password storage. |
| `cmd/api/handlers_auth.go` | Deleted (bcrypt signup/login). |
| `cmd/api/handlers_auth_test.go` | Deleted (tested the removed signup handler). |
| `internal/magiclink/` | Deleted (magic-link flow fully retired). |

---

## 5. What was added

- **`lib/home/home_screen.dart`** — the signed-in shell. Owns one view model per tab and hosts Browse / Submit / Alerts in an `IndexedStack` behind a `NavigationBar`, so tab state survives switching.
- **`/home` route** in `lib/main.dart`.
- **`test/login_test.dart`** — three widget tests:
  1. successful login navigates to `/home`;
  2. invalid email shows an error and stays put;
  3. connection failure shows a readable message.
- **CORS** on the Go router, allowing `http://localhost:*` / `https://localhost:*` with credentials, so Flutter web can call the API.
- **`docs/AUTH_LOGIN_FIX_REPORT.md`** — this report.
- Updated **`Learninng.md`** and **`docs/endpoints-consumption.md`**.

---

## 6. Auth as it now stands

```
User types email
      │
      ▼
POST /auth/login  { "email": "..." }
      │
      ├─ email invalid ──────────────► 400 "valid email required"
      │
      ├─ user does not exist ────────► INSERT new user (role=user, can_repost=false)
      ├─ user exists ────────────────► SELECT existing user
      │
      ▼
200 { "token": "<JWT, 24h TTL>" }
      │
      ▼
AuthHandlerImpl.login() saves the JWT in SessionStore (flutter_secure_storage)
      │
      ▼
LoginScreen navigates to /home
      │
      ▼
ApiClient interceptor attaches "Authorization: Bearer <jwt>" to every request
```

There is **no password, no signup step, no email verification, and no magic link**. Any valid-looking email creates or reuses an account. This is deliberate: the product only needs an address to send notifications to.

---

## 7. Verification evidence

| Check | Result |
|---|---|
| Live `POST /auth/login` | `200` + valid JWT |
| Live CORS preflight (`OPTIONS`) from a browser origin | `200` + correct `Access-Control-Allow-*` headers |
| `flutter analyze` | No issues |
| `flutter test` | 4/4 passing (3 login tests + app-build test) |
| `flutter build web --debug` | Succeeds |
| `go build ./...` | Clean |
| `go vet ./...` | Clean |
| `go test ./...` | All packages pass |

---

## 8. How to run

```powershell
# Terminal 1 — backend
cd C:\Users\samue\Scoutship
go run ./cmd/api          # expects "api listening on :8080"

# Terminal 2 — app
cd C:\Users\samue\Scoutship\scoutship
flutter run -d chrome     # or: flutter run -d windows
```

Then enter any email and press **Get Started**.

> If you change `main.dart`, routes, or add files, do a **full restart** (`q`, then `flutter run`). Hot reload will not pick up new routes or new files.

---

## 9. Lessons / rules to prevent recurrence

1. **A `ChangeNotifier` with no listener is a silent no-op.** Every screen that renders view-model state must wrap that subtree in `ListenableBuilder` (or `AnimatedBuilder`, or `provider`). Add this to code review.
2. **A successful action must visibly change the screen.** If a handler can succeed, the UI must navigate, show a confirmation, or update state. "Nothing happened" is always a bug, never an acceptable success state.
3. **Return a result from async view-model methods** (`Future<bool>`) when the view needs to branch on success. Don't rely on the view inspecting flags after the fact.
4. **Never surface `e.toString()` to users.** Map transport errors to actionable text ("Is the backend running on port 8080?").
5. **One auth layer, one layout.** Delete superseded folders when replacing an approach, otherwise the next person (or agent) edits the wrong copy.
6. **Test the button, not just the build.** The old `widget_test.dart` only pumped the app; it passed while login was fundamentally broken. Tap the control and assert the destination.

---

## 10. Known gaps / recommended next steps

| Item | Detail |
|---|---|
| **No auth rate limiting** | `POST /auth/login` is currently unlimited. The old docs claimed 3 requests / 15 min per IP; that code lived in the deleted `handlers_auth.go`. Recommend re-adding `httprate.LimitByIP(5, 15*time.Minute)` on `/auth/login`. |
| **No login persistence gate** | The app always starts at the login screen even if a valid token is stored. A small `AuthGate` that checks `SessionStore.isLoggedIn` on startup would skip the form. |
| **Web image upload** | `SubmitViewModel` uses `dart:io File`, which is unsupported at runtime on Flutter web. Submitting text works; image upload needs `XFile`/bytes for web. |
| **Layout convention** | Auth lives in `lib/features/auth/`, the other features live at `lib/<name>/`. Pick one convention before the codebase grows. |
| **Role bootstrap** | Email-only login always creates `role='user'`. Promoting the first admin/reviewer must be done directly in the database or via an admin token. |
