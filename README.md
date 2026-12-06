# DocsBuddy

Track your family's appliances, vehicles and documents, with service reminders
so you never miss a renewal. Flutter app (iOS + Android) that talks to `docsbuddy-server`.

## Getting started

```bash
flutter pub get
```

**Offline (no backend, seeded demo data):**
```bash
flutter run --dart-define-from-file=config/fake.json
```

**Against `docsbuddy-server`** (start it with `make up` in that repository):
```bash
cp config/dev.example.json config/dev.json   # set API_BASE_URL (http://localhost:8290 for a local server)
flutter run --dart-define-from-file=config/dev.json
```
`config/dev.json` is gitignored — see [config/README.md](config/README.md).
VS Code launch configurations for both are in `.vscode/launch.json`.

**Widget catalog** (every widget and screen, light/dark, any screen size and
font scale):
```bash
flutter run -d chrome -t widgetbook/main.dart
```
See [widgetbook/README.md](widgetbook/README.md).

After changing freezed models run `dart run build_runner build`; translations
are generated from `lib/l10n/app_en.arb` on `flutter pub get` / `flutter run`.

## Tests

```bash
flutter test
```
That includes the end-to-end flows and the regression tests for the defects found in the 2026-11-27 pass. To run
them on a phone or simulator, read [docs/e2e-testing.md](docs/e2e-testing.md).

## Docs

| Topic | File |
|---|---|
| Server, and the build settings the app needs | [docs/server-setup.md](docs/server-setup.md) |
| Google / Apple / Microsoft sign-in | [docs/social-sign-in.md](docs/social-sign-in.md) |
| Swapping or adding a backend | [docs/backends.md](docs/backends.md) |
| Localization | [docs/localization.md](docs/localization.md) |
| Theming & dark mode | [docs/theming.md](docs/theming.md) |
| End-to-end tests | [docs/e2e-testing.md](docs/e2e-testing.md) |
| Known issues and what is not done | [docs/known-issues.md](docs/known-issues.md) |
| How each end-to-end finding was settled | [docs/e2e-findings.md](docs/e2e-findings.md) |
| The API the app calls | `docs/MOBILE_API.md` in `docsbuddy-server` |
| Push notifications | [docs/push-setup.md](docs/push-setup.md) |
| Google Play release | [docs/play-store-release.md](docs/play-store-release.md) |
