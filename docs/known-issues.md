# Known issues, limits and what is not done

State at version 2.5.0 (42), 2026-12-07. The 37 defects of the 2026-11-27 pass are fixed (see
[e2e-findings.md](e2e-findings.md)); what follows is what remains. Server-side items are in the server repository's
`docs/MOBILE_API.md` ("Not done" and "How the rest would be done").

## Not built (change requests)

| Item | Notes |
|---|---|
| Change the phone number in the app | The server has the calls (code by SMS plus password). The number is only used for WhatsApp reminders, which do not exist yet, so the value is low |
| Connect or disconnect sign-in providers | The web portal has it. Linking from the app needs one new server route that runs the web's link journey in the system browser |
| Confirm the email address inside the app | The link in the email opens the web portal. A six-digit code, as in the reset email, is the simpler way |
| WhatsApp reminders | The server has no WhatsApp sender; the switch stays off |
| Start or join another family while already in one | The family switcher lists families, and create and join exist only on the empty state |
| Terms for a new account made by a sign-in from the Sign-in screen | The Sign-up screen requires the tick; a new person arriving by Google or Microsoft from the Sign-in screen is registered with the terms accepted for them |
| A first password for an account that only uses Google or Microsoft | The change-password screen always asks for a current password. How the server treats an account with none has not been checked |
| The server's password rule on the client | The app checks length and shows a strength meter; the server requires an uppercase letter and a digit and its message arrives in English |

## Not verified

- **Real services.** Real mail, Google, Microsoft, Apple, Firebase (FCM, APNs) and SMS have only been run against stand-ins.
  The first real mail test on the production server failed on its own SMTP settings (port and `SMTP_TLS` did not match), not in the app.
- **Android has never been run.** iOS only, in the simulator; no physical device.
- **Simulator walk-through of this build** covered: sign-in, the dashboard, marking a reminder done, a signed document link, an
  invite code, two-factor on and off, and the Profile and Settings screens. Not walked through: sign-up with the terms box and
  "check your email", forgot-password by code, joining by code from a second account, add or edit with a photo, the
  two-step step at sign-in, Google sign-in, the back-button prompt, delete account (destructive).
- **Calls added in this release, never made against a live server from the app:** hand over ownership, switch family, delete
  account, and password change for an account with two-step verification. Their endpoints are covered by the server's tests.
- **On a real device:** tapping a notification, a denied camera permission, push delivery, the OS return from a browser sign-in.
- **Production sign-in** (`https://admin-docsbuddy.mytechbytes.in`) has been checked only as far as the server's answers; no
  account has signed in from the app yet.

## Known limits

- Viewer restrictions hide controls in the app; the server is what enforces them.
- Push, email reminders, Apple and Microsoft sign-in are off in a build until their `FEATURE_…` flag is set (see
  [feature-flags.md](feature-flags.md)); push also needs the Firebase key on the server.
- The proof-of-password dialog does not dispose its text controllers (no crash).
- Some edited files are not indented as `dart format` would write them; the formatter was not run so as not to rewrite whole files.
- The design records and architecture HTML from the Supabase era carry a note rather than a rewrite.
- A phone that is offline shows the load error with Retry; there is no offline cache.

## Backlog from the end-to-end pass (not addressed)

- **Engineering:** run `analyze` and `test` on every pull request (the workflows are manual), `release-aab.yml` uploads without
  tests, the iOS job pins a different Flutter version from the others, iOS has no `GoogleService-Info.plist` (no crash
  reporting or push there), contract tests against a live `docsbuddy-server`, take "today" from `clockProvider`.
- **Accessibility:** "Forgot password?", "Skip", "Sign up" and "+ Add" are bare `GestureDetector`s (small targets, no button
  semantics); the terms checkbox needs a label and a larger target; icon-only buttons need tooltips.
- **Performance:** search providers are kept for every query typed; file picks load the whole file with no size limit.
- **Product:** completion history, an offline cache for assets and documents, refresh "days left" when the app resumes or the
  date changes, currency fixed to ₹, delete a room, choose the role when inviting (the app always invites as Member), one
  password rule everywhere.
