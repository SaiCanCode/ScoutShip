# Learninng — Connecting the Scoutship Flutter App to Backend Endpoints

This file is the working guide for how the Flutter app talks to the Go API.
It reflects the **current** code on disk, not the earlier magic-link/password
plans.

If something here disagrees with the code, the code wins — and this file
should be corrected.

> **What changed most recently:** authentication is now **email-only**.
> There is no password, no signup screen, no magic link, and no email
> verification. The user types an email, gets a JWT, and lands on the home
> screen. Read section 4 first.

---

## 0. The big picture

```
Flutter widget
   │  user taps "Get Started"
   ▼
ViewModel (ChangeNotifier)           ← holds state, validates input
   │  calls a method
   ▼
Handler (data layer)                 ← knows the endpoint URL + JSON shape
   │  _api.dio.post/get
   ▼
ApiClient (Dio + interceptor)        ← base URL + attaches Bearer token
   │  HTTP
   ▼
Go API on :8080
   │
   ▼
Postgres
```

Two rules make the rest of this file easy to follow:

1. **Views never call handlers.** Views call view-model methods.
2. **View models never touch Dio.** They call handlers.

The third rule is the one that broke login for days, and it gets its own
section (section 5):

3. **A view must listen to its view model**, or nothing on screen ever
   changes.

---

## 1. Dependencies (`scoutship/pubspec.yaml`)

```yaml
dependencies:
  flutter:
    sdk: flutter
  cupertino_icons: ^1.0.8
  dio: ^5.4.0
  flutter_secure_storage: ^9.0.0
  image_picker: ^1.0.0
```

```bash
flutter pub get
```

- `dio` — HTTP client.
- `flutter_secure_storage` — stores the JWT (Keychain / Keystore / DPAPI /
  browser storage).
- `image_picker` — chooses a screenshot to submit.

---

## 2. Base URL and the API client (`lib/core/api/api_client.dart`)

```dart
import 'package:dio/dio.dart';
import 'package:scoutship/core/session/session_store.dart';

class ApiClient {
  static const String baseUrl = 'http://localhost:8080';
  // Android emulator: 'http://10.0.2.2:8080'
  // Physical device:  'http://<your-LAN-IP>:8080'

  final Dio _dio;
  final SessionStore _session;

  ApiClient({required SessionStore session})
      : _session = session,
        _dio = Dio(BaseOptions(
          baseUrl: baseUrl,
          connectTimeout: const Duration(seconds: 30),
          receiveTimeout: const Duration(seconds: 30),
          headers: {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
        )) {
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await _session.readToken();
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          return handler.next(options);
        },
        onError: (DioException e, handler) async {
          if (e.response?.statusCode == 401) {
            await _session.clear();
          }
          return handler.next(e);
        },
      ),
    );
  }

  Dio get dio => _dio;
  SessionStore get session => _session;
}
```

Two things to notice:

- **Every request is authenticated automatically.** Nothing in a feature
  adds the `Authorization` header by hand.
- **`session` is exposed**, because the auth handler stores the token
  through `_api.session.saveToken(...)`.

---

## 3. Session store (`lib/core/session/session_store.dart`)

```dart
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SessionStore {
  static const _tokenKey = 'scoutship_jwt';
  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  Future<void> saveToken(String token) async {
    await _storage.write(key: _tokenKey, value: token);
  }

  Future<String?> readToken() async {
    return await _storage.read(key: _tokenKey);
  }

  Future<void> clear() async {
    await _storage.delete(key: _tokenKey);
  }

  Future<bool> get isLoggedIn async {
    final token = await readToken();
    return token != null && token.isNotEmpty;
  }
}
```

---

## 4. Auth — email only (`lib/features/auth/`)

### 4.1 Endpoint

```
POST /auth/login
Content-Type: application/json

{ "email": "user@example.com" }

200 { "token": "<jwt>" }
400 "valid email required"
```

The server **creates the user if the email is new** and returns the
existing user otherwise. There is no signup endpoint.

### 4.2 Data layer (`lib/features/auth/data/auth_handler.dart`)

```dart
import 'package:scoutship/core/api/api_client.dart';

abstract class AuthHandler {
  Future<void> login(String email);
  Future<bool> isLoggedIn();
}

class AuthHandlerImpl implements AuthHandler {
  final ApiClient _api;

  AuthHandlerImpl(this._api);

  @override
  Future<void> login(String email) async {
    final response = await _api.dio.post(
      '/auth/login',
      data: {'email': email},
    );
    if (response.statusCode == 200) {
      final token = response.data['token'] as String;
      await _api.session.saveToken(token);
    } else {
      throw Exception('Login failed');
    }
  }

  @override
  Future<bool> isLoggedIn() => _api.session.isLoggedIn;
}
```

### 4.3 View model (`lib/features/auth/viewmodel/login_view_model.dart`)

The important detail is the **return type**: `Future<bool>`. The view needs
to know whether to navigate, and that decision must come from the state
layer, not from inspecting flags after the fact.

```dart
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:scoutship/features/auth/data/auth_handler.dart';

class LoginViewModel extends ChangeNotifier {
  final AuthHandler _auth;
  String _email = '';
  bool _loading = false;
  String? _error;

  LoginViewModel(this._auth);

  String get email => _email;
  bool get loading => _loading;
  String? get error => _error;

  void setEmail(String value) {
    _email = value.trim();
    _error = null;
    notifyListeners();
  }

  Future<bool> login() async {
    if (!_email.contains('@') || _email.startsWith('@') || _email.endsWith('@')) {
      _error = 'Please enter a valid email address.';
      notifyListeners();
      return false;
    }

    _loading = true;
    _error = null;
    notifyListeners();

    try {
      await _auth.login(_email);
      return true;
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      if (status != null) {
        _error = 'Login failed (server returned $status).';
      } else if (e.type == DioExceptionType.connectionError ||
          e.type == DioExceptionType.connectionTimeout) {
        _error = 'Cannot reach the server. Is the backend running on port 8080?';
      } else {
        _error = 'Network error: ${e.type.name}.';
      }
    } catch (_) {
      _error = 'Something went wrong. Please try again.';
    } finally {
      _loading = false;
      notifyListeners();
    }

    return false;
  }
}
```

### 4.4 Screen (`lib/features/auth/view/login_screen.dart`)

```dart
class LoginScreen extends StatefulWidget {
  final LoginViewModel viewModel;

  const LoginScreen({super.key, required this.viewModel});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _emailController = TextEditingController();

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final ok = await widget.viewModel.login();
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pushReplacementNamed('/home');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 450),
          child: ListenableBuilder(          // ← THE critical line
            listenable: widget.viewModel,
            builder: (context, _) {
              final vm = widget.viewModel;
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: _emailController,
                    enabled: !vm.loading,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'Email',
                      hintText: 'you@example.com',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: vm.setEmail,
                    onSubmitted: (_) => _submit(),
                  ),
                  if (vm.error != null) ...[
                    const SizedBox(height: 12),
                    Text(vm.error!, style: const TextStyle(color: Colors.red)),
                  ],
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: FilledButton(
                      onPressed: vm.loading ? null : _submit,
                      child: vm.loading
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Get Started'),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
```

---

## 5. The rule that broke login: a view model must be listened to

This is the single most important lesson in the project so far.

`ChangeNotifier.notifyListeners()` **does not rebuild anything by itself**.
It only notifies listeners. If no widget is registered as a listener, the
call is a silent no-op.

### Broken pattern

```dart
class LoginScreen extends StatelessWidget {   // ← stateless
  final LoginViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    return ElevatedButton(
      onPressed: viewModel.login,
      child: viewModel.loading                 // ← read once, never again
          ? const CircularProgressIndicator()
          : const Text('Get Started'),
    );
  }
}
```

What the user experiences: they tap, the request goes out, the token is
saved, and **the screen does not change at all**. It looks broken.

### Working pattern

```dart
ListenableBuilder(
  listenable: viewModel,
  builder: (context, _) => ElevatedButton(
    onPressed: viewModel.loading ? null : _submit,
    child: viewModel.loading
        ? const CircularProgressIndicator()
        : const Text('Get Started'),
  ),
)
```

Now every `notifyListeners()` re-runs the builder and the spinner appears,
the button disables, and the error text renders.

**Apply this to every screen that renders view-model state:** Login,
Browse, Submit, and Alerts all use `ListenableBuilder` for exactly this
reason.

### Two more navigation lessons

- **Success must move the user.** `login()` returns `true`, and the screen
  calls `Navigator.pushReplacementNamed('/home')`. A successful action with
  no visible outcome is a bug.
- **Check `mounted` after every `await`** before touching `context`.
  Otherwise a fast back-navigation produces "use of context after dispose".

---

## 6. The signed-in shell (`lib/home/home_screen.dart`)

After login, the app replaces the login route with `/home`. This shell owns
one view model per tab and keeps all three alive with `IndexedStack`, so
switching tabs does not reset scroll position or reload data.

```dart
class HomeScreen extends StatefulWidget {
  final InjectionContainer di;
  const HomeScreen({super.key, required this.di});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _index = 0;

  late final BrowseViewModel _browse = BrowseViewModel(widget.di.browseHandler);
  late final SubmitViewModel _submit = SubmitViewModel(widget.di.submitHandler);
  late final AlertsViewModel _alerts = AlertsViewModel(widget.di.alertsHandler);

  @override
  void dispose() {
    _browse.dispose();
    _submit.dispose();
    _alerts.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: [
          BrowseScreen(viewModel: _browse),
          SubmitScreen(viewModel: _submit),
          AlertsScreen(viewModel: _alerts),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.search), label: 'Browse'),
          NavigationDestination(icon: Icon(Icons.add_circle_outline), label: 'Submit'),
          NavigationDestination(icon: Icon(Icons.notifications_none), label: 'Alerts'),
        ],
      ),
    );
  }
}
```

---

## 7. Submit — `POST /submissions`

Multipart upload. Requires a JWT (any logged-in user).

### Handler (`lib/submit/data/submit_handler.dart`)

```dart
class SubmitHandler {
  final ApiClient _api;
  SubmitHandler(this._api);

  Future<int> submit({required String? text, File? image}) async {
    if ((text == null || text.isEmpty) && image == null) {
      throw Exception('Either text or image is required');
    }

    final formData = FormData();
    if (text != null && text.isNotEmpty) {
      formData.fields.add(MapEntry('text', text));
    }
    if (image != null) {
      final fileName = '${DateTime.now().millisecondsSinceEpoch}.jpg';
      formData.files.add(MapEntry(
        'image',
        await MultipartFile.fromFile(image.path, filename: fileName),
      ));
    }

    final response = await _api.dio.post(
      '/submissions',
      data: formData,
      options: Options(contentType: 'multipart/form-data'),
    );

    if (response.statusCode == 201) {
      return response.data['id'] as int;
    } else if (response.statusCode == 409) {
      throw DuplicateSubmissionException(response.data['duplicate_of'] as int);
    } else {
      throw Exception('Failed to submit: ${response.statusCode}');
    }
  }
}

class DuplicateSubmissionException implements Exception {
  final int existingId;
  DuplicateSubmissionException(this.existingId);

  @override
  String toString() => 'Duplicate submission (original id: $existingId)';
}
```

Response shapes:

```
201 { "id": 123, "status": "pending_review" }
409 { "duplicate_of": 45 }          // perceptual-hash duplicate
```

The view model calls `submit()` and stores `submissionId`; the screen renders
it inside a `ListenableBuilder`. Same pattern as auth.

> **Platform note:** this handler uses `dart:io File`. It works on Android,
> iOS, Windows, macOS and Linux. Flutter **web** cannot construct a
> `dart:io File` at runtime, so image upload needs `XFile`/bytes on web.
> Text-only submission is fine everywhere.

---

## 8. Browse — `GET /postings`

Public. No token required, but the interceptor attaches one if present.

### Handler (`lib/browse/data/browse_handler.dart`)

```dart
class BrowseHandler {
  final ApiClient _api;
  BrowseHandler(this._api);

  Future<List<Posting>> search({String? role, String? location}) async {
    final response = await _api.dio.get(
      '/postings',
      queryParameters: {
        if (role != null && role.isNotEmpty) 'role': role,
        if (location != null && location.isNotEmpty) 'location': location,
      },
    );
    if (response.statusCode == 200) {
      final list = response.data as List<dynamic>;
      return list.map((e) => Posting.fromJson(e as Map<String, dynamic>)).toList();
    }
    throw Exception('Failed to load postings');
  }
}
```

### Model (`lib/browse/model/posting.dart`)

```dart
class Posting {
  final int id;
  final String title;
  final String? companyName;
  final String? location;
  final List<String> skillTags;
  final String? field;
  final String? opportunityType;

  factory Posting.fromJson(Map<String, dynamic> json) => Posting(
        id: json['id'] as int,
        title: json['title'] as String,
        companyName: json['company_name'] as String?,
        location: json['location'] as String?,
        skillTags:
            (json['skill_tags'] as List<dynamic>?)?.cast<String>().toList() ?? [],
        field: json['field'] as String?,
        opportunityType: json['opportunity_type'] as String?,
      );

  Posting({
    required this.id,
    required this.title,
    this.companyName,
    this.location,
    this.skillTags = const [],
    this.field,
    this.opportunityType,
  });
}
```

### Screen loading on open

The view model has no constructor side effects. The screen triggers the
first load after the first frame:

```dart
@override
void initState() {
  super.initState();
  WidgetsBinding.instance.addPostFrameCallback((_) {
    widget.viewModel.load();
  });
}
```

`addPostFrameCallback` matters: calling `notifyListeners()` during
`initState` (before `build`) is legal but pointless, because no listener is
attached yet. Loading after the first frame guarantees the rebuild lands.

---

## 9. Saved searches — `POST /saved-searches`

Requires a JWT. Rate limited to 20/hour per user.

### Handler (`lib/alerts/data/alerts_handler.dart`)

```dart
class AlertsHandler {
  final ApiClient _api;
  AlertsHandler(this._api);

  Future<int> create({
    String? roleQuery,
    String? locationQuery,
    List<String>? skillTags,
    String frequency = 'daily',
  }) async {
    final response = await _api.dio.post(
      '/saved-searches',
      data: {
        if (roleQuery != null && roleQuery.isNotEmpty)
          'role_query': roleQuery,
        if (locationQuery != null && locationQuery.isNotEmpty)
          'location_query': locationQuery,
        if (skillTags != null && skillTags.isNotEmpty)
          'skill_tags': skillTags,
        'frequency': frequency,
      },
    );

    if (response.statusCode == 201) {
      return response.data['id'] as int;
    }
    throw Exception('Failed to create saved search');
  }
}
```

Response: `201 { "id": 456 }`.

The view model exposes `savedSearchId`; the screen shows "Alert created!"
inside a `ListenableBuilder`.

---

## 10. Dependency injection (`lib/core/di/injection_container.dart`)

One singleton, constructed once, shared by every screen. This is also what
`HomeScreen` receives.

```dart
import 'package:scoutship/core/api/api_client.dart';
import 'package:scoutship/core/session/session_store.dart';
import 'package:scoutship/features/auth/data/auth_handler.dart';
import 'package:scoutship/submit/data/submit_handler.dart';
import 'package:scoutship/browse/data/browse_handler.dart';
import 'package:scoutship/alerts/data/alerts_handler.dart';

class InjectionContainer {
  static final InjectionContainer _instance = InjectionContainer._internal();
  factory InjectionContainer() => _instance;

  late final SessionStore sessionStore;
  late final ApiClient apiClient;
  late final AuthHandler authHandler;
  late final SubmitHandler submitHandler;
  late final BrowseHandler browseHandler;
  late final AlertsHandler alertsHandler;

  InjectionContainer._internal() {
    sessionStore = SessionStore();
    apiClient = ApiClient(session: sessionStore);
    authHandler = AuthHandlerImpl(apiClient);
    submitHandler = SubmitHandler(apiClient);
    browseHandler = BrowseHandler(apiClient);
    alertsHandler = AlertsHandler(apiClient);
  }
}
```

---

## 11. Wiring (`lib/main.dart`)

```dart
void main() {
  final di = InjectionContainer();
  runApp(MyApp(di: di));
}

class MyApp extends StatelessWidget {
  final InjectionContainer di;
  const MyApp({super.key, required this.di});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Scoutship',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF2E7D32),
      ),
      home: LoginScreen(viewModel: LoginViewModel(di.authHandler)),
      routes: {
        '/home': (context) => HomeScreen(di: di),
      },
    );
  }
}
```

`pushReplacementNamed('/home')` removes the login screen from the back
stack, so pressing Back after signing in does not return to the form.

---

## 12. Running it, CORS, and platform URLs

### Start the backend

```powershell
cd C:\Users\samue\Scoutship
go run ./cmd/api
# "api listening on :8080"
```

### Start the app

```powershell
cd C:\Users\samue\Scoutship\scoutship
flutter run -d chrome      # web
flutter run -d windows     # desktop
```

### CORS (web only)

A browser blocks cross-origin calls unless the server opts in. The Go
router therefore has:

```go
r.Use(cors.Handler(cors.Options{
    AllowedOrigins:   []string{"http://localhost:*", "https://localhost:*"},
    AllowedMethods:   []string{"GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"},
    AllowedHeaders:   []string{"Accept", "Authorization", "Content-Type"},
    AllowCredentials: true,
}))
```

Because `Content-Type: application/json` is not a "simple" request, the
browser sends an `OPTIONS` preflight first. The middleware answers it.

Desktop builds do not use CORS at all.

### Base URL per platform

| Target | Base URL |
|---|---|
| Windows / macOS / Linux desktop | `http://localhost:8080` |
| Chrome / Edge | `http://localhost:8080` |
| Android emulator | `http://10.0.2.2:8080` |
| Physical phone | `http://<LAN-IP>:8080` |

---

## 13. Testing the connection

### 13.1 By hand, before touching Flutter

```powershell
# Health
Invoke-RestMethod http://localhost:8080/health

# Login (creates the user if new)
$body = '{"email":"me@example.com"}'
Invoke-RestMethod -Method POST -Uri http://localhost:8080/auth/login `
  -ContentType 'application/json' -Body $body
# → { token: "eyJ..." }
```

If this fails, the problem is the backend, not Flutter. Always check this
first.

### 13.2 With a widget test (`scoutship/test/login_test.dart`)

This is the regression test for the bug described in section 5. It asserts
that tapping the button actually **navigates**, which the old
"does the app build?" test never did.

```dart
class _FakeAuthHandler implements AuthHandler {
  _FakeAuthHandler({this.failWith});
  final Object? failWith;

  @override
  Future<void> login(String email) async {
    if (failWith != null) throw failWith!;
  }

  @override
  Future<bool> isLoggedIn() async => false;
}

Widget _app(AuthHandler handler) => MaterialApp(
      home: LoginScreen(viewModel: LoginViewModel(handler)),
      routes: {
        '/home': (_) => const Scaffold(body: Text('HOME_SCREEN')),
      },
    );

testWidgets('successful login navigates to home', (tester) async {
  await tester.pumpWidget(_app(_FakeAuthHandler()));
  await tester.enterText(find.byType(TextField), 'someone@example.com');
  await tester.tap(find.text('Get Started'));
  await tester.pumpAndSettle();
  expect(find.text('HOME_SCREEN'), findsOneWidget);
});
```

Run:

```powershell
cd scoutship
flutter test
```

---

## 14. Endpoint cheat sheet (current)

| Endpoint | Method | Auth | Body / params | Flutter handler |
|---|---|---|---|---|
| `/health` | GET | none | — | — |
| `/postings` | GET | none | `?role=`, `?location=` | `BrowseHandler.search()` |
| `/auth/login` | POST | none | `{"email":"..."}` | `AuthHandlerImpl.login()` |
| `/submissions` | POST | any user | multipart: `text`, `image` | `SubmitHandler.submit()` |
| `/saved-searches` | POST | any user | `{"role_query":...,"location_query":...,"skill_tags":[...],"frequency":"daily"}` | `AlertsHandler.create()` |
| `/postings/{id}/repost` | POST | `can_repost` flag | `{}` | *(not wired in app)* |
| `/admin/submissions` | GET | reviewer/admin | `?limit=` | *(not wired)* |
| `/admin/submissions/{id}/approve` | POST | reviewer/admin | `{"field":...,"opportunity_type":...}` | *(not wired)* |
| `/admin/submissions/{id}/reject` | POST | reviewer/admin | `{}` | *(not wired)* |
| `/admin/sources` | POST | admin | `{"name":...,"source_type":...}` | *(not wired)* |
| `/admin/users/{id}/role` | PATCH | admin | `{"role":...,"can_repost":...}` | *(not wired)* |

**Removed endpoints — do not use:**

| Endpoint | Why it is gone |
|---|---|
| `POST /auth/signup` | Email-only login creates users on the fly. |
| `POST /auth/request-link` | Magic-link auth was retired. |
| `GET /auth/verify` | Same. |

### Rate limits (as implemented)

| Endpoint | Limit | Window | Keyed by |
|---|---|---|---|
| `GET /postings` | 100 | 15 min | IP |
| `POST /submissions` | 5 | 1 hour | Authenticated user ID |
| `POST /saved-searches` | 20 | 1 hour | Authenticated user ID |
| `POST /auth/login` | *none yet* | — | — |

> `POST /auth/login` is currently **not** rate limited. Older docs claimed
> 3 requests / 15 minutes; that code was removed with the password handler.
> Add `httprate.LimitByIP(5, 15*time.Minute)` when you want it back.

---

## 15. File structure (actual)

```
lib/
  main.dart                     # MaterialApp, routes, DI
  core/
    api/api_client.dart         # Dio + base URL + JWT interceptor
    session/session_store.dart  # secure token storage
    breakpoints/breakpoints.dart# Responsive(mobile/tablet/desktop)
    di/injection_container.dart # single DI container
  features/
    auth/
      data/auth_handler.dart        # POST /auth/login
      viewmodel/login_view_model.dart
      view/login_screen.dart
  home/
    home_screen.dart            # signed-in shell: Browse/Submit/Alerts tabs
  browse/
    model/posting.dart
    data/browse_handler.dart    # GET /postings
    viewmodel/browse_view_model.dart
    view/browse_screen.dart
  submit/
    model/submission.dart
    data/submit_handler.dart    # multipart POST /submissions
    viewmodel/submit_view_model.dart
    view/submit_screen.dart
  alerts/
    model/saved_search.dart
    data/alerts_handler.dart    # POST /saved-searches
    viewmodel/alerts_view_model.dart
    view/alerts_screen.dart
test/
  login_test.dart               # login → navigate regression test
  widget_test.dart              # app builds
```

> **Layout note:** auth sits under `lib/features/auth/` while the other
> features sit at `lib/<name>/`. Pick one convention before this grows —
> the code works either way, but mixed layouts are easy to mis-edit.

---

## 16. Key connection rules

1. **Views never call handlers.** Views call view-model methods.
2. **View models never call Dio.** They call handlers.
3. **Every view that renders view-model state listens to it** via
   `ListenableBuilder(listenable: viewModel, ...)`. `notifyListeners()` with
   no listener is a silent no-op.
4. **Async view-model methods that gate navigation return a result**
   (`Future<bool>`), and the view branches on it.
5. **A successful action must visibly change the screen** — navigate, show a
   confirmation, or update a list. "Nothing happened" is always a bug.
6. **The JWT is attached automatically** by the `ApiClient` interceptor. Do
   not add `Authorization` headers by hand.
7. **401 clears the session** in the interceptor.
8. **Use `FormData` + `MultipartFile` for uploads**; send JSON for
   everything else.
9. **Map transport errors to human text.** Never show `e.toString()`.
10. **Check `mounted` after every `await`** before using `context`.
11. **Restart the app after adding files or routes.** Hot reload will not
    pick up a new `routes:` entry or a new file.

---

## 17. Troubleshooting: "the button does nothing"

Check these in order:

| Check | How | Fix |
|---|---|---|
| Is the backend up? | `Invoke-RestMethod http://localhost:8080/health` | `go run ./cmd/api` |
| Does the endpoint work without Flutter? | PowerShell POST from section 13.1 | Fix backend first |
| Is the screen listening? | Search the screen for `ListenableBuilder` | Wrap the stateful subtree |
| Is there navigation on success? | Does the view `await` the call and `Navigator...`? | Add it |
| Is the request failing? | Read `vm.error`; it should now be human-readable | See the message |
| Did you hot-reload a new route? | Full restart (`q`, `flutter run`) | Restart |
| Web only: CORS? | Browser devtools → Network → the `OPTIONS` request | Add/verify CORS middleware |
| Stale duplicate code? | `flutter analyze` + search for two auth folders | Delete the unused copy |

If the spinner appears but never stops, the request is hanging: check the
base URL and that nothing is blocking port 8080.
