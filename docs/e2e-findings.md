# Issues and improvements

From the end-to-end pass of 2026-11-27 (commit `b9d61cc`), and what became of each item. How to run the tests:
[e2e-testing.md](e2e-testing.md).

**Status (2026-12-06): every item below is fixed, settled by the move to `docsbuddy-server`, or recorded under "Not done".**
Each defect that a test reproduced (BUG) is now a regression test in `integration_test/flows/known_issues.dart` and runs
with the rest of the suite. The sections below keep the original findings; the **Now** column or line says how each was
settled.

| Prefix | Meaning |
|---|---|
| **BUG** | Reproduced by a test in `integration_test/flows/known_issues.dart` (headless, on the in-memory backend). |
| **CR** | Found by reading the code. **Not reproduced.** |
| **BE** | Backend, read from `supabase/` as it was at `HEAD~1`. Resolved by the move to `docsbuddy-server`. |

## How each group was settled

| Items | Now |
|---|---|
| BUG-05, 06, 09, 10, 21 (nothing reset when the person changed) | Everything of one person's watches a session counter (`sessionEpochProvider`) and is read again when somebody signs in or out; the background syncs run above the router, are disposed at sign-out (which clears the scheduled notifications), and register the phone again for the next person |
| BUG-01, 02, 03 (disposed text controller) | The dialogs and the edit sheet own their controllers (`showTextPrompt`, `_EditInfoSheet`); the family dialogs too |
| BUG-04, CR-01 (reset flow) | The server does not sign anyone in when a code is checked, nor make an account; the router also keeps a person in the reset screens while a recovery is in progress, for a backend that does |
| BUG-07, 08, CR-07 (password change) | The current password is always asked for and checked by the server (so a two-step account is not asked for its code again); the other devices are signed out |
| BUG-11, 12, 13 (sign-up) | "Check your email" after a sign-up that needs confirmation; the Terms box starts unticked and its links open the site's pages; the social buttons need the box too |
| BUG-14, 15, 17 (amounts) | One parser reads `12,50`, `1.234,56`, `42,000`; an amount that is not a number is refused with a message; editing keeps the paise |
| BUG-16 | Taking an asset out of its room works, in the app's fake and on the server |
| BUG-18, 19 | The date pickers widen their limits to the date they show |
| BUG-20 | There is no one-year horizon: every open service is loaded |
| BUG-22 | New services use the person's own "tell me" days |
| BUG-23 | A save says how many files were lost |
| BUG-24 | Deleting a document asks first |
| BUG-25 | The document count follows uploads and deletions |
| BUG-26 | Profile → Notification preferences opens the Settings tab |
| BUG-27, 28, 29 | Translated: the phone error, the password hints and labels, the photo sheet (which also follows the dark theme) |
| BUG-30 | A refused camera or photo permission is explained |
| BUG-31 | Back goes to the step before; on the first step it asks before throwing away what was typed |
| BUG-32, 37 | A shared error view with Retry, inside a scrollable (so pull to refresh works); offline says so, not "something went wrong" |
| BUG-33 | The app asks for notification permission when the reminders start to be scheduled |
| BUG-34 | Only owners and admins are offered Invite; a viewer is offered no add, edit or delete |
| BUG-35, 36 | Month ends are clamped and counted from the purchase date (31 Aug + 6 months = 28 Feb); days are counted in UTC dates, so a clock change loses no day |

## Settled by the move to `docsbuddy-server` (BE)

BE-00 to BE-05 are resolved: the schema lives in the server; completing a date needs the write permission in its family;
anyone but the owner can leave; the owner's membership changes only when ownership is handed on; a code never changes the
role of someone already in; a recurring date is brought up to date in one go.

## Code-review items (CR)

| ID | Now |
|---|---|
| CR-01 | Resolved: "forgot password" never makes an account |
| CR-02 | Fixed: a release build without a server address refuses to start, and `release-aab.yml` fails without an `https` `API_BASE_URL` |
| CR-03 | Fixed: the app works in the family the server calls active and has a switcher (and a way to start or join another) |
| CR-04 | Fixed: tapping a reminder notification opens its asset, whether the app was running or the tap started it |
| CR-05 | Resolved: the server issues no token until the second step is done; the app only has a session after it |
| CR-06 | Fixed: Settings → Personal information → Delete account asks twice, then for the password |
| CR-07 | Fixed: see BUG-07 |
| CR-08 | Resolved: the server removes a thing's files with it (after 30 days) |
| CR-09 | Resolved: the server sends the asset's name with each service |
| CR-10 | Resolved: the server compares room names whole and refuses a second room of the same name |
| CR-11 | Fixed: the onboarding and profile texts no longer promise WhatsApp; the eight-person limit is enforced by the server |
| CR-12 | Fixed: the Roadmap and Backend rows are only in debug builds |
| CR-13 | Fixed: turning the app lock off takes the device check (except the escape for a phone that lost its screen lock) |
| CR-14 | Fixed: a failed load of the notification settings is said so (with Retry) and never overwritten with defaults; "Active sessions" reports its failure |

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
- Add contract tests against a local `docsbuddy-server`. (The fakes now follow its rules for passwords, codes and sign-up.)
- Make "today" come from `clockProvider`; reminder maths calls `DateTime.now()` directly.
