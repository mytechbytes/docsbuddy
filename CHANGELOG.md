# Changelog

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
