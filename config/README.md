# Local build configuration

Compile-time values for `flutter run` / `flutter build`, read by
`lib/core/config/env.dart` via `String.fromEnvironment`.

| File | Committed | Use |
|---|---|---|
| `dev.example.json` | yes | Template: copy to `dev.json` |
| `dev.json` | **no** (gitignored) | The DocsBuddy server you develop against |
| `fake.json` | yes | Offline in-memory backend, no server needed |

```bash
cp config/dev.example.json config/dev.json   # then set API_BASE_URL
flutter run --dart-define-from-file=config/dev.json
flutter run --dart-define-from-file=config/fake.json
```

`API_BASE_URL` is where `docsbuddy-server` answers. Against the server started with `make up`, the iOS simulator
reaches it at `http://localhost:8290`; an Android emulator reaches this machine at `http://10.0.2.2:8290`. Debug builds
may use `http`; release builds need `https`.

Nothing secret belongs here: the app holds no keys. Provider secrets (Google, Microsoft, Apple), the Firebase service
account and the database passwords belong to the server (`docsbuddy-server/backend-java/.env`).

CI does not use these files: workflows pass `API_BASE_URL` from the GitHub repository secret of that name.
