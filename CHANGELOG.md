# Changelog

## 2.6.0 (43) — 2026-12-07

**New**
- Choose the role (Admin, Member or Viewer) when inviting someone to the family.
- Delete a room from its screen; its things stay, with no room.
- Change or remove your mobile number: the password, then a code texted to the new number.
- Choose the currency prices are written in (Settings → Currency).
- A new account made by signing in with Google, Apple or Microsoft from the Sign-in screen asks you to accept the Terms first.

**Better**
- The password rule (8 or more characters, an uppercase letter and a number) is checked on the phone at sign-up, in your language.
- "Days left" are read again when the app comes back to the front and when the date changes.
- Pictures over 10 MB and documents over 25 MB are refused before they load, with a message.
- Screen readers: buttons and links are announced as such and have 44-point targets; icon buttons have names.
- The search results are no longer kept for every word typed.

**Engineering**
- Analysis and tests run on every pull request and push to `develop` and `main`; the release build runs them before uploading.
  All workflows use Flutter 3.47.5.

## 2.5.0 (42) — 2026-12-07

The app now talks to `docsbuddy-server` instead of Supabase.

**Backend**
- Sign-in with email and password, Google and Microsoft (system browser, one-time code), two-step verification with
  recovery codes, password reset by a six-digit code, and invitations by an eight-character code.
- Bearer tokens kept in the Keychain or Keystore, refreshed one request at a time; a session ends cleanly when the
  backend refuses it.
- Reminders are sent by the server (email and push); local notifications remain as a fallback.
- Release builds refuse to start without an `https` `API_BASE_URL`.

**New in the app**
- Delete account, hand a family over to another member, switch between families.
- Tapping a reminder notification opens its asset.
- Viewers are offered no add, edit or delete; only owners and admins can invite.
- The terms box starts unticked and its links open the site's pages.
- Turning the app lock off needs the device check.

**Fixed** (all of the 37 defects of the 2026-11-27 end-to-end pass; see `docs/e2e-findings.md`)
- Another person signing in on the same phone no longer sees the last one's data, notifications or push registration.
- Prices read correctly (`12,50`, `1.234,56`) and keep their paise; month-end and daylight-saving dates no longer drift.
- Dialogs no longer crash; failed loads show Retry; lost uploads and refused camera permissions are reported.
- The password change is checked by the server and ends the other sessions.

Known issues and what is not done: `docs/known-issues.md`.
