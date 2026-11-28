# End-to-end tests

Each test starts the whole app the way `main.dart` does (startup screen → providers → router → screens), then uses
it by tapping and typing, and checks both the screen and what reached the backend.

## Run

Headless, no device (also part of plain `flutter test`, so CI runs it):

```bash
flutter test test/e2e
```

On a simulator, emulator or phone (`flutter devices` lists the ids):

```bash
flutter test integration_test/app_test.dart -d <device id>
```

One flow:

```bash
flutter test test/e2e --plain-name "password reset"
```

Last full run (2026-11-27): all 40 flows passed headless and on an iPhone 17e simulator (iOS 27.2), where they take
about 18 minutes. Android has not been run.

## What is covered

| File in `integration_test/flows/` | Workflows |
|---|---|
| `auth_flows.dart` | Startup, onboarding, sign-up, sign-in, Google button, password reset, sign-out, relaunch, route guards |
| `asset_flows.dart` | Add (picker and wizard), photo, invoice, edit, delete; reminder create → view → edit → done → delete; documents; empty account |
| `browse_flows.dart` | Dashboard cards, filters, grouping, notification inbox, push refresh, search, rooms |
| `account_flows.dart` | Family, profile, appearance, language, reminder preferences, password change, two-factor, app lock |
| `resilience_flows.dart` | Failed start-up, short outage, failed save, dead links, layout on small screens, large text, Arabic, French |

## What is real and what is not

Real: app code, router, providers, screens, translations, and the SharedPreferences-backed stores.

Replaced (`integration_test/support/`): the backend (in-memory), notifications, push, biometrics, camera and gallery,
file picker, share sheet and URL launcher.

So these tests do **not** exercise: Supabase and its repositories, row-level security, real OAuth or email links, deep
links from the OS, real system permission prompts, notification delivery, or Crashlytics. A pass here says the app's
own flows work against a well-behaved backend.

## Known defects

`flows/known_issues.dart` holds one test per confirmed defect. Each asserts the correct behaviour, so it fails until the
defect is fixed and is skipped by default. To see which still reproduce:

```bash
tool/e2e_known_issues.sh
```

Add a time zone with daylight saving to include BUG-36:

```bash
TZ=America/New_York tool/e2e_known_issues.sh
```

One at a time matters: some of these crash the widget tree, which would fail every test after them in the same run.
When you fix a defect, move its test into the matching flow file. The list is in [e2e-findings.md](e2e-findings.md).

## Writing a flow

```dart
appTest('add a room', (tester, app) async {
  final ui = await app.launchSignedIn(tester);
  await ui.tab(AppTab.rooms);
  await ui.enter(ui.hinted(ui.l.catalogAddNewRoom), 'Balcony');
  await ui.tapIcon(Icons.add_circle_outline);
  await ui.reveal(find.text('Balcony'));
});
```

- Take copy from `ui.l`, not string literals.
- `ui.tap` / `ui.press` scroll the target into view and wait for the app to settle.
- Read the backend through `app.query(tester, ...)`: the fakes answer after a timer that only runs while pumping.
- Data added directly to the backend is not seen by screens that already loaded it. Add it before signing in.
- Special backend behaviour belongs in `support/backends.dart`; pass it with `create: () => E2EApp(...)`.
