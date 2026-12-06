# Issues and improvements

From the end-to-end pass of 2026-11-27 (commit `b9d61cc`). How to run the tests: [e2e-testing.md](e2e-testing.md).

Three levels of evidence, kept apart on purpose:

| Prefix | Meaning |
|---|---|
| **BUG** | Reproduced by a test in `integration_test/flows/known_issues.dart` (headless, on the in-memory backend). |
| **CR** | Found by reading the code. **Not reproduced.** |
| **BE** | Backend, read from `supabase/` as it was at `HEAD~1`. The deployed database was **not** checked. Resolved by the move to `docsbuddy-server`. |

No app code was changed by this pass. The BE items were settled by moving to `docsbuddy-server` (below); the BUG and CR
items are still open unless a line says otherwise.

## Fix first

1. **BUG-05**: the next account on a phone sees the previous account's data.
2. **BUG-04** + **CR-01**: password reset does not reach the "new password" screen, and asking for a code can create an account.
3. **BUG-06**: two-factor is skipped on the second sign-in.
4. **CR-02**: a release build without backend secrets accepts any password.
5. ~~**BE-01**: any signed-in user may be able to complete another family's reminders.~~ Resolved by the server.

BUG-05, 06, 09 and 10 share one cause: nothing is reset when the signed-in user changes. Providers (and
`RemoteCatalogRepository._familyId`) live as long as the app. Keying a `ProviderScope` or the backend overrides on the
user id, and clearing notifications and the push token on sign-out, addresses all four.

## Reproduced defects

### Critical

| ID | Problem | Where | Suggested fix |
|---|---|---|---|
| BUG-04 | Verifying the emailed code creates a session (the SDK saves it in `verifyOTP`), so the route guard sends the user from the reset flow to the dashboard. The new-password screen never opens. The test uses a fake that mirrors this. | `routing/app_router.dart:55`, `auth/data/auth_remote_data_source.dart:80` | Treat "recovery in progress" as its own state that allows `/reset-password`; use `resetPasswordForEmail` + `OtpType.recovery`. |
| BUG-05 | After signing out, the next account sees the previous account's assets. | `bootstrap/backend_module.dart:44`, `catalog/data/remote_catalog_repository.dart:26` | Rebuild all user-scoped providers and repositories when the user id changes. |
| BUG-06 | Sign out and in again: the two-factor challenge is not shown (the earlier "not required" answer is cached). | `security/application/security_providers.dart:33` | Make the provider depend on the auth state. |

### High

| ID | Problem | Where | Suggested fix |
|---|---|---|---|
| BUG-07 | Leaving "Current password" empty skips the check and changes the password. | `settings/application/change_password_controller.dart:23` | Require it for password accounts; give social-only accounts a separate "set password" path. |
| BUG-09 | Reminder notifications stay scheduled after sign-out, showing asset names. | `reminders/application/reminder_notification_sync.dart` | `replaceAll([])` on sign-out. |
| BUG-14 | In French or Spanish, `12,50` is saved as `1250`. | `catalog/domain/catalog_inputs.dart:162` | Parse with the locale's `NumberFormat`. |
| BUG-20 | A reminder more than 365 days away is missing from the dashboard, its counts, search and room pages. | `catalog/domain/catalog_repository.dart:9` | Fetch all open reminders, or say "next 12 months" and keep search unlimited. |
| BUG-23 | A failed attachment upload is silent: the reminder saves, the file is gone. Add-asset invoices and photo behave the same way (by code). | `reminders/application/reminder_editor_controller.dart:29`, `catalog/application/editor_controllers.dart:41` | Report the failed count and offer retry. |
| BUG-32 | After a longer outage the dashboard shows an error with no retry, and pull-to-refresh does nothing. Other screens use the same error layout. | `dashboard/presentation/dashboard_tab.dart:123` | Shared error view with Retry, inside a scrollable. |

### Medium

| ID | Problem | Where / fix |
|---|---|---|
| BUG-01 | Adding a custom appliance type throws "TextEditingController was used after being disposed" and breaks the screen. | `add_asset_page.dart:173`. Own the controller in a `StatefulWidget` dialog. The check is a debug assertion: release builds are unlikely to show it. |
| BUG-02 | Same crash when renaming a room. | `room_detail_page.dart:146` |
| BUG-03 | Same crash after saving personal information. | `profile_page.dart:184` |
| BUG-08 | Change Password says other devices will be signed out. The app never does it. | `change_password_controller.dart:30`. Call `signOutOtherDevices`, or remove the sentence. |
| BUG-10 | The next account never registers the phone for push (and the old registration is not removed). | `devices/application/push_registration.dart:17` |
| BUG-11 | With email confirmation on, sign-up returns to sign-in with no message. | `sign_up_page.dart:51`. Show "check your email". |
| BUG-12 | The Terms checkbox is ticked in advance. | `sign_up_page.dart:27`. Consent should be opt-in. |
| BUG-13 | Terms of Service and Privacy Policy look like links but cannot be opened. | `sign_up_page.dart:176` |
| BUG-15 | Saving an edit rounds the price (4200.75 → 4201). Reminder cost has the same code. | `add_asset_page.dart:61`, `add_reminder_page.dart:53` |
| BUG-16 | Choosing "No room" when editing keeps the old room. | `remote_catalog_repository.dart:183`, `fake_catalog_repository.dart:201` |
| BUG-17 | A price such as `42k` is dropped without a message. | `catalog_inputs.dart:162`. Validate. |
| BUG-18 | Opening the date picker on a reminder more than a year overdue hits an assertion. | `add_reminder_page.dart:89`. Clamp `firstDate` to the current value. |
| BUG-19 | Same for a purchase date before 2000. | `add_asset_page.dart:139` |
| BUG-21 | Completing a reminder leaves the old notifications scheduled until the dashboard is visible again; closing the app first keeps them. Likely cause: Riverpod 3 pauses the covered screen's listeners. The silent-push refresh is wired the same way. | `home_shell.dart`. Run the syncs above the router. |
| BUG-22 | Automatically added reminders ignore the user's default offsets. | `editor_controllers.dart:33` |
| BUG-24 | Deleting a document has no confirmation. | `attachment_widgets.dart:339` |
| BUG-30 | A denied camera permission throws and nothing is shown. | `core/media/media_picker.dart:15`. Catch and explain. |
| BUG-31 | The system Back button on step 2 or 3 closes the add-asset form and loses the input (add-reminder is built the same way). | `PopScope`: go back a step, confirm before discarding. |
| BUG-34 | A viewer is offered "Invite member" (add and edit buttons are not role-aware either, by code). | `family_widgets.dart:116` |
| BUG-35 | Month-end dates drift: 31 Aug + 6 months becomes 3 Mar. | `default_reminders.dart:19`. Clamp to the month's last day, as the database does. |
| BUG-36 | Days-left is off by one across a daylight-saving change (needs such a time zone). Notification dates subtract in the same way (`reminder_alerts.dart:23`). | `catalog_models.dart:140`. Compare in UTC. |
| BUG-37 | Offline, the dashboard says "Something went wrong" instead of the network message: `.wait` wraps the failure in `ParallelWaitError`, which is also logged as an unexpected error. Room detail uses the same construct. | `dashboard_controller.dart:57`, `catalog_providers.dart:94` |

### Low

| ID | Problem | Where / fix |
|---|---|---|
| BUG-25 | The profile's document count does not change after uploads. | `document_providers.dart:36`. Invalidate on upload and delete. |
| BUG-26 | Profile → "Notification preferences" only goes back; from an asset page it does not reach Settings. | `profile_page.dart:92` |
| BUG-27 | The phone-number error is English in every language. | `profile_page.dart:171`. Use `failureText`. |
| BUG-28 | Password strength hints and labels are English. | `password_policy.dart:21` |
| BUG-29 | The camera / gallery / files sheet is English; it also uses fixed light colours in dark mode (by code). | `media_picker.dart:17`, `:69` |
| BUG-33 | The app itself asks for notification permission only from "Send test notification". Android relies on Firebase start-up to ask and iOS on the plugin, so this bites only an Android build where Firebase fails to start. | `notification_service.dart:68` |

## Found by reading the code (not reproduced)

| ID | Severity | Problem |
|---|---|---|
| CR-01 | Critical | "Forgot password" calls `signInWithOtp` without `shouldCreateUser: false`; the SDK default is `true`, so an unknown email gets a new account (`auth_remote_data_source.dart:76`). |
| CR-02 | Critical | With no `API_BASE_URL` the app falls back to the fake backend (`core/config/env.dart:31`). `release-aab.yml` passes empty values when the secrets are missing and can upload that build to Play. Fail the build instead. |
| CR-03 | High | A user in more than one family gets an arbitrary one: `families … limit(1)`. Adding an asset first auto-creates "My Home"; joining a family afterwards may keep showing "My Home". |
| CR-04 | High | Tapping a reminder notification does nothing special: a payload is set but no tap handler is registered. |
| CR-05 | High | The two-factor gate exists only inside `HomeShell`; it shows the app while loading and allows it if the check fails. Other routes are not guarded. |
| CR-06 | High | No in-app account deletion (already on the roadmap; both stores require it). |
| CR-07 | Medium | Changing the password re-signs in with the password only. For two-factor accounts the server may then refuse the update (needs AAL2). Check against the real project. |
| CR-08 | Medium | Deleting an asset says its documents are removed; the stored files stay. Deleting one document removes the file before the row, so a failed second step leaves a broken entry. |
| CR-09 | Medium | With the real backend, reminders loaded per asset have an empty asset name, so the detail sheet's subtitle is blank (`remote_catalog_repository.dart:118`). |
| CR-10 | Medium | Room lookup uses `ilike` with the raw name, so `%` and `_` act as wildcards. Renaming a room to an existing name is not prevented. |
| CR-11 | Medium | Onboarding promises "push, email or WhatsApp" and "up to 8 members", and Add Reminder promises push to the family. Those channels are switched off and no limit is enforced. |
| CR-12 | Medium | The Roadmap screen and the "Backend" row ship to users, including internal setup notes. |
| CR-13 | Medium | App lock can be turned off without authenticating. |
| CR-14 | Low | If notification settings fail to load, defaults are shown as if saved, and the next change would overwrite the real ones. Opening "Active sessions" has no error handling. |

## Backend (from `HEAD~1`) — resolved by `docsbuddy-server`

| ID | Severity | Problem |
|---|---|---|
| BE-00 | High | Resolved: the schema now lives in `docsbuddy-server` (`modules/docsbuddy/db`), and there is no Supabase to restore. Was: Commit "Removed Supabase From Here" deleted the migrations and Edge Functions. No copy was found in the sibling `docsbuddy-*` folders, and `README`/`docs` still point to `supabase/`. Confirm where the schema now lives; otherwise restore it. |
| BE-01 | Critical | Resolved: completing a date needs the write permission in the date's own family; an outsider is told there is nothing there (`FamilyPolicyTest`). Was: `complete_asset_date` is `security definer` with no membership check and no `revoke`, so it appears callable by anyone with a reminder id. |
| BE-02 | High | Resolved: anyone but the owner leaves with `POST /teams/{id}/leave`; the owner is asked to hand the family on. Was: Only admins have a write policy on `family_members`. A member or viewer who taps "Leave family" deletes 0 rows, gets no error and stays in the family. |
| BE-03 | High | Resolved: the owner's membership changes only when ownership is handed on. Was: The same policy lets an admin demote or remove the owner through the API; the protection is only in the app. |
| BE-04 | Medium | Resolved: a code never changes the role of someone already in the family, and is not used up. Was: `accept_invite` overwrites the role on conflict, so an owner redeeming their own "member" invite is demoted. |
| BE-05 | Medium | Resolved: a recurring date is brought up to date in one go, counting from its anchor day (`DatesTest`). Was: Completing a long-overdue recurring reminder advances one period only, so it stays overdue. |

## Improvements

**Product**
- Delete a room; transfer ownership before an owner leaves.
- Choose the role when inviting (the app always invites as Member) and share the code with the share sheet.
- Completion history: a finished reminder disappears without a record.
- Offline cache for assets and documents; pull-to-refresh on Assets and the other lists.
- Refresh "days left" when the app resumes or the date changes.
- Currency is fixed to ₹; make it a preference.
- One password rule everywhere (sign-up, reset and change differ).

**Accessibility**
- "Forgot password?", "Skip", "Sign up", "+ Add" are bare `GestureDetector`s: small targets, no button semantics.
- The 20×20 Terms checkbox needs a label and a larger target.
- Add tooltips to the search, bell and other icon-only buttons.

**Performance**
- Search providers (`family`, not `autoDispose`) are kept for every query typed, and the Assets list shows a loader on each keystroke.
- File picks load whole files into memory (`withData: true`) with no size limit.

**Engineering**
- All three workflows are manual. Run `analyze` + `test` on every pull request.
- `release-aab.yml` uploads to Play without running analyze or tests.
- The iOS job pins Flutter 3.44.2; the others use 3.47.5.
- iOS has no `GoogleService-Info.plist`, so no crash reporting or push there.
- The fakes are more forgiving than the server (no session on code verification, any password accepted), which is why
  the earlier tests passed over BUG-04. Make the fakes follow server rules.
- Add contract tests against a local `docsbuddy-server`.
- Make "today" come from `clockProvider`; reminder maths calls `DateTime.now()` directly.
