# Server and build settings

The app has no backend of its own: it talks to `docsbuddy-server`, which keeps the data, signs people in, stores the
files and sends the reminders. This page says what the app needs from it. How to run the server is in that repository's
README, and the move from Supabase is in its `docs/MIGRATION_FROM_SUPABASE.md`.

## Running against a server

```bash
cp config/dev.example.json config/dev.json    # set API_BASE_URL
flutter run --dart-define-from-file=config/dev.json
```

| Where the app runs | `API_BASE_URL` |
|---|---|
| iOS simulator, or a desktop build | `http://localhost:8290` |
| Android emulator | `http://10.0.2.2:8290` |
| A phone, or a release build | `https://` the server's public address |

Debug builds may use `http`; release builds need `https`. Without `API_BASE_URL` (and with no `BACKEND`) the app runs
against the in-memory fake, so every screen can be seen without a server. `BACKEND=fake` or `BACKEND=api` chooses
explicitly.

## What the server needs for the app

| Setting on the server | Why |
|---|---|
| `APP_REDIRECT_URIS` contains `in.mytechbytes.docsbuddy://login-callback` (the default) | Google and Microsoft sign-in return to the app by this address. It is registered in `AndroidManifest.xml` and `Info.plist` |
| Google and Microsoft client settings | The buttons work only when the provider is set up there ([social-sign-in.md](social-sign-in.md)) |
| `FCM_SERVICE_ACCOUNT_JSON` | Push to phones ([push-setup.md](push-setup.md)) |
| Mail settings and the worker | Reminders and the reset and invitation emails |

The app holds no keys of its own: not a database key, not a provider secret.

## Seeing it work

`make seed` in the server's repository makes sample accounts (`owner@example.com` and others, with the password you set
as `SEED_PASSWORD`). Sign in as one of them, add an asset with a reminder, mark the reminder done, and look at the same
family from the web portal.

## Releases

`API_BASE_URL` is passed to the build as a repository secret of that name ([play-store-release.md](play-store-release.md)).
A release build refuses to start with an `http` address.
