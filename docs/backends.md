# Backends

The app talks to its backend only through repository interfaces
(`features/*/domain/*_repository.dart`). Which implementation is used is
decided in one place: `lib/bootstrap/`.

| Piece | Role |
|---|---|
| `bootstrap/backend_module.dart` | `BackendModule` — abstract factory with one `createXRepository()` per repository, plus `backendOverrides()` which binds any module to the providers (and applies shared rules such as rebuilding family-scoped repos). |
| `bootstrap/backends/api_backend.dart` | The `docsbuddy-server` implementation. It owns the HTTP client, the session kept in secure storage and the browser hand-off for Google and Microsoft sign-in. |
| `bootstrap/backends/fake_backend.dart` | In-memory implementation for local dev, tests and screenshots. |
| `bootstrap/dependencies.dart` | `createBackend(BackendKind)` — the only `switch` over backends. |
| `core/config/env.dart` | `BackendKind` enum (`fake`, `api`); `--dart-define=BACKEND=fake|api`, and `API_BASE_URL` for the server. |

Backend-neutral building blocks: `core/data/file_storage.dart` (`FileStorage`),
`core/data/json.dart`, `core/error/app_failure.dart`.

## The server implementation

- `core/data/api/api_client.dart` — base URL, bearer header, one token refresh at a time (callers that fail with 401 wait
  for the refresh in flight and retry once), JSON decoding, multipart uploads.
- `core/data/api/api_session.dart` — the tokens, kept in the Keychain or Keystore through `SecureStore`.
- `core/data/api/api_exception.dart` — `guardApi()` maps HTTP status and network errors to `AppFailure`
  (401 → `AuthFailure`, 422 → `ValidationFailure`, 5xx → `ServerFailure`, offline → `NetworkFailure`).
- `core/data/api/api_family.dart` — which family the app works in (the one the server calls active).
- `core/data/api/oauth_browser.dart` — opens the system browser for Google and Microsoft and waits for the return link.
- `features/<f>/data/api_<f>_repository.dart` — one repository per domain interface. With the server owning rules such
  as family resolution and find-or-create, each repository method is usually one call.

The calls themselves are listed in `docsbuddy-server/docs/MOBILE_API.md`.

## Adding another backend

1. Write `features/<f>/data/<name>_<f>_repository.dart` for each domain interface.
2. Add a value to `BackendKind`, write `bootstrap/backends/<name>_backend.dart implements BackendModule` (the compiler lists
   any repository you missed), and add one case to `createBackend()`.
3. Run with `--dart-define=BACKEND=<name>`.

Nothing in `domain/`, `application/` or `presentation/` changes. Reuse each feature's repository tests against the new
implementation (mock the HTTP layer).
