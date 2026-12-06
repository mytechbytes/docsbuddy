# Release TODO — DocsBuddy internal testing

Status of what's needed to ship a Play **internal testing** build.
`[x]` = done in the repo · `[ ]` = your action (account/keys/hosting).

> ⚠️ **Scope reality check.** The core product is built: onboarding → auth →
> families → dashboard, assets & reminders, documents, and notifications (see
> §G). What's still missing vs the design handoff — rooms, appliance picker,
> profile, security/2FA, asset photos — is tracked in **§H** and
> `docs/design-gap.md`. Decide if that's acceptable for testers to see.

## A. Backend (`docsbuddy-server`) — guide: `docs/server-setup.md`
- [x] Schema, permissions and API (`docsbuddy-server`, `modules/docsbuddy`)
- [x] App wiring (`API_BASE_URL`)
- [ ] Deploy the server (its `backend-java/DEPLOYMENT.md`) and note its public `https` address
- [ ] On the server: `APP_REDIRECT_URIS` includes `in.mytechbytes.docsbuddy://login-callback`
- [ ] On the server: mail settings, so the reset and invitation emails and the reminders go
- [x] Google sign-in works through the server's browser hand-off
- [ ] (Optional) Apple / Microsoft providers on the server — see `docs/social-sign-in.md`;
      their buttons stay **off in the app** until the build flag is set (`docs/feature-flags.md`)
- [ ] (Optional) Firebase service account on the server (`FCM_SERVICE_ACCOUNT_JSON`) for push —
      how to obtain it: `docs/service-credentials.md`

## B. Signing key (you lost the old one)
- [ ] Generate a new upload keystore (`keytool -genkey … -alias upload`)
- [ ] **Request upload key reset** in Play Console (Protected with Play → Play
      Store protection → Protect app signing key → upload the new cert PEM);
      wait for Google approval — see `docs/play-store-release.md`

## C. GitHub secrets (Settings → Secrets and variables → Actions)
- [ ] `ANDROID_KEYSTORE_BASE64` (`base64 -i docsbuddy-upload.jks`)
- [ ] `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`
- [ ] `API_BASE_URL` (the server's `https` address, baked into the build)
- [ ] (Optional) `PLAY_SERVICE_ACCOUNT_JSON` for auto-upload — you're uploading
      manually, so skip

## D. Deep links / App Links
- [x] Android verified `https` intent-filter (`autoVerify="true"`) + scheme fallback
- [x] `Env.authRedirectUrl` = the HTTPS URL
- [x] iOS `Runner.entitlements` prepared (`applinks:docsbuddy.mytechbytes.in`)
- [x] **Host on the domain** (over HTTPS, `application/json`, no redirects):
      `/.well-known/assetlinks.json` (Play App Signing **SHA-256**) and
      `/.well-known/apple-app-site-association` (**Apple Team ID**) — both
      serve HTTP 200 today; re-check `assetlinks.json` lists every signing
      fingerprint you ship with (Play App Signing, GitHub-built, debug)
- [ ] After install, verify: `adb shell pm verify-app-links --re-verify in.mytechbytes.docsbuddy`
- [ ] **iOS only:** enable Associated Domains in Xcode (Signing & Capabilities)
      once iOS signing exists — intentionally not pre-wired (would break signed builds)

## E. Build & upload the AAB (manual)
- [x] `version:` in `pubspec.yaml` (now 2.5.0+42; the code must exceed the last upload) and release signing config
- [x] `Release AAB + Play deploy (manual)` workflow builds the signed AAB
- [ ] Run it (Actions → Run workflow) → download `docsbuddy-release-aab`
- [ ] Play Console → Internal testing → Create release → upload the AAB → add
      testers → roll out

## F. Play Console first-time requirements
- [ ] App created with package **`in.mytechbytes.docsbuddy`** (must match the v29 listing)
- [ ] **Privacy policy URL** (e.g. `https://docsbuddy.mytechbytes.in/privacy`)
- [ ] Data safety form, content rating, target audience
- [ ] Confirm **Play App Signing** is enabled
- [ ] Store listing assets — **icon + feature graphic ready in `store/`**; screenshots still to capture (testing tracks are light)

## G. Known gaps / next features
- [x] Core features: assets, locations & reminders (dashboard, asset CRUD, add
      reminder)
- [x] Catalog, documents and family on the server (`docsbuddy-server`); its tests and a run in the iOS simulator cover
      them. **Not tried with real mail, push or social sign-in.**
- [x] On-device reminder notifications (local scheduler, 30/7/1-day @ 09:00)
- [x] FCM wired (Android): google-services.json + firebase_messaging + device-token registration with the server
- [x] FCM sender — the server sends reminders and family sync wakes through Firebase (`FCM_SERVICE_ACCOUNT_JSON`).
      **Not live-tested.**
- [x] App icon applied via `flutter_launcher_icons` (`assets/icon/*`); regenerate
      with `dart run flutter_launcher_icons`
- [x] Original logo applied everywhere: `assets/icon/source_logo.png` drives
      all launcher/store assets (`tool/apply_brand_icon.py`, no redrawing)
      and renders in-app via `DbLogo` on every page header
- [x] Release build green on CI — AGP 9 / Flutter plugin JVM-target (→17) and
      `compileSdk` (→36) alignment handled in `android/build.gradle.kts` via the
      AGP variant `finalizeDsl` hook; signed AAB artifact produced
- [x] Branded splash: launcher-icon tint with the mark centred (Android 12+ system
      splash, older Android launch window, iOS `LaunchScreen.storyboard`), then a
      Flutter startup screen with step-by-step progress and a retry on failure
      (`lib/bootstrap/startup_gate.dart`)
- [ ] KGP deprecation: device_info_plus, flutter_timezone, package_info_plus,
      passkeys_android, ua_client_hints still apply the legacy Kotlin Gradle
      Plugin — only a warning today, will break a future Flutter; bump them when
      Built-in-Kotlin versions ship
- [ ] iOS push: GoogleService-Info.plist + APNs key (when shipping iOS)
- [ ] iOS signing + provisioning (Team ID, certs) if you ship iOS

## H. Design ↔ code gap — feature action items

Full detail + per-screen comparison in `docs/design-gap.md`. Screens: **11 of
21 done, 4 partial, 6 missing.** Almost nothing needs new tables — the work is
Dart models → repository mapping → screens.

### Done (shipped screens)
- [x] 00a–d Onboarding carousel
- [x] 01 Dashboard — redesigned to match handoff
- [x] 07 Asset detail — redesigned to match handoff
- [x] 09–13 Auth — sign-in/up (Google live; Apple/Microsoft buttons disabled until provider setup), forgot, OTP, reset
- [x] `updatePassword` repo method (backend for Change password screen)
- [x] Document upload path to the server (pattern reused for photos)

### Data layer (schema already had the columns) — **phase 1 done**
- [x] A1 `Asset`: `serial_no, purchase_date, purchase_price, store,
      image_url, location_id` surfaced + model/serial/purchase/store inputs
      on Add asset
- [x] A2 Asset photos: upload to `docsbuddy-files` (path on
      `assets.image_url`, signed at render); picker on Add asset +
      change-photo on detail; thumbnails on dashboard, asset list, detail
      (room cards land with Rooms)
- [x] A3 Per-reminder `notify_offsets`: model + repos, real values rendered
      on rows/banner, scheduler uses per-service offsets (offsets-chips
      editor ships with the Add-reminder page rework)
- [x] A4 Category catalog: `0005_seed_categories.sql` seeds 19 types with
      default services; asset create auto-seeds them (AMC date overrides);
      explicit `asset_dates.kind`; `metadata.category` backfilled →
      `category_id` FK
- [x] A5 Profile data: `ProfileRepository` + avatar upload + timezone sync
- [x] A6 Real locations: `public.locations` backs `locations()` with counts /
      kind / hierarchy; find-or-create on asset save; `0006` backfills the
      old `metadata.location` shortcut into FKs
- [x] A7 `NotificationPrefsRepository` + provider (channels, default offsets,
      quiet hours)
- [x] A7b Prefs wired: Settings toggles (Push/Email/WhatsApp) +
      default-offsets editor; new reminders use the preferred offsets
- [x] A8 Service layer: `asset_dates` surfaced as the Service entity with
      per-service offsets and provider / policy no. / cost / notes
      (**`0006_service_fields.sql`**); add-reminder sheet collects them;
      documents carry `asset_date_id`; "Mark as done" wires
      `complete_asset_date()` roll-forward
- [ ] A8b Per-service document grouping on asset detail + attach-document in
      the reminder flow

### Pending — screens
- [x] 02 Rooms (add-room composer, photo cards + upload, asset counts,
      Rooms tab)
- [x] 03 Room detail (hero photo + change, rename, appliance grid with day
      pills, "Add here" flow)
- [x] 04 Asset list polish (in-page search bar, photo thumbnails, type chips)
- [x] 05 Appliance picker (searchable catalog list → add-asset)
- [x] 06 Add appliance — 3-step flow: category grid (responsive 1/2/3
      cols, incl. Other) → appliance type for that category (+ custom
      "Others" with per-type properties) → details with optional existing-
      room dropdown; camera capture everywhere, multi-select invoices,
      rooms FAB with photo-at-create
- [x] 08 Add reminder → 4-step flow (type → details → notification
      settings → attachments w/ thumbnails + image viewer): type tile grid, "in N days" helper,
      offsets chips (pref-defaults), service-scoped attach document,
      family-push note
- [x] 14 Profile (avatar edit + upload, Verified badge, stats row, family
      card + invite, edit-info sheet)
- [x] 15 Settings restyle: Account / Notifications / Family / App sections
      (Security & 2FA row placeholder until screen 17)
- [x] 16 Change password screen (re-auth verify, strength meter)
- [x] 17 Security: 2FA TOTP (QR + verify) with AAL2 step-up on sign-in,
      biometric unlock, app lock/auto-lock with lock screen, sign-out other
      devices (recovery codes cut — account recovery is password reset)

### Pending — wiring & debt
- [x] Wire decorative UI: search page, notification inbox (offset-window
      derived; dot only when overdue), stat-card "View ›" deep links,
      reminder-type filter sheet, avatar bound to `avatar_url` + tap →
      Profile
- [x] Migrate `assets.metadata` **location** to real `locations` rows +
      `location_id` FK with backfill (`0006_service_fields.sql`)
- [ ] Migrate `assets.metadata` **category** to the `category_id` FK when the
      catalog is seeded (with A4)
- [x] WhatsApp reminders channel: `0007_whatsapp_channel.sql` +
      `send-reminders-whatsapp` Edge Function (Meta Cloud API, log-deduped);
      **you:** deploy + `WHATSAPP_ACCESS_TOKEN`/`WHATSAPP_PHONE_NUMBER_ID`
      secrets + daily cron (see the function README). Settings toggle = A7b
- [x] Dashboard stats: all tiles count services (Active Services / Secured /
      Expiring Soon / Expired) + full-width Total Active Appliances card
