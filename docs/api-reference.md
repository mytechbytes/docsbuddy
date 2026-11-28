# DocsBuddy API (Go backend)

The REST contract for a Go server that replaces Supabase. **Built:** the server in `../docsbuddy-server`
implements endpoints 1–85. Where it differs from the first proposal, an "As built" note says how.

Built from the app's repository interfaces (`lib/features/*/domain/*_repository.dart`) and the Supabase schema and
Edge Functions as they were in git at commit `98481a7` (they were removed in `b9d61cc`). It also closes the server
side of several items in [e2e-findings.md](e2e-findings.md); those are marked, for example *(fixes BUG-16)*.

**Sign-in methods:** email and password, mobile number (SMS code), Google, Microsoft. There is no existing data to
migrate: the server starts with an empty database.

**Authentication is built into this API** (no outside auth provider). Design, rules and tables:
[api-auth.md](api-auth.md).

## Contents

1. [Conventions](#1-conventions)
2. [Errors](#2-errors)
3. [Enums and objects](#3-enums-and-objects)
4. [Endpoint index](#4-endpoint-index)
5. [Auth](#5-auth) · [Two-factor](#6-two-factor) · [Profile and settings](#7-profile-and-settings) ·
   [Families](#8-families) · [Categories and rooms](#9-categories-and-rooms) · [Assets](#10-assets) ·
   [Reminders](#11-reminders) · [Documents](#12-documents)
6. [Server rules](#13-server-rules)
7. [Background jobs](#14-background-jobs)
8. [Database](#15-database)
9. [Changes needed in the app](#16-changes-needed-in-the-app)
10. [Decisions for you](#17-decisions-for-you)

---

## 1. Conventions

| Topic | Rule |
|---|---|
| Base URL | `https://api.docsbuddy.mytechbytes.in/v1` (suggested) |
| Auth | `Authorization: Bearer <access_token>` on everything not marked **Public** |
| Body | `application/json`; file uploads are `multipart/form-data` |
| Names | `snake_case` |
| IDs | UUID strings. The app treats a category id as real only if it is a UUID |
| Date | `YYYY-MM-DD` (due dates, purchase dates) |
| Timestamp | RFC 3339 UTC, `2026-11-27T09:30:00Z` |
| Time of day | `HH:mm`, 24-hour |
| Money | JSON number with up to 2 decimals. Store as `numeric(12,2)` or integer paise; never `float64` arithmetic |
| Missing values | Send `null`; do not omit fields in responses |
| Lists | Wrapped: `{ "items": [...] }`. No pagination in v1 (family-sized data) |
| Replace vs patch | `PUT` replaces the editable fields (`null` clears). `PATCH` changes only what is sent |
| No content | `204` with empty body |
| Tracing | Every response carries `X-Request-ID` |

**Tokens.** Access token: JWT, 15 minutes. Refresh token: opaque, 30 days, rotated on every use; reuse of an old one
revokes that session.

**Active family.** Assets, rooms, reminders and documents belong to a family. List and create calls work on the
caller's **active family** (`active_family_id`, [section 8](#8-families)). Calls on one item (`/assets/{id}`) check
membership of that item's family and answer `404` to outsiders.

## 2. Errors

```json
{
  "error": {
    "code": "phone_invalid",
    "message": "Use the international format, e.g. +91 9812345678.",
    "fields": { "phone": "phone_invalid" },
    "request_id": "01JDQ8Z3M4"
  }
}
```

`code` is stable and drives the app's translated message. `message` is English fallback text. `fields` is optional.

| HTTP | `code` | App `FailureReason` |
|---|---|---|
| 400 | `invalid_request` | — (shows `message`) |
| 401 | `unauthorized`, `token_expired`, `session_revoked` | `notSignedIn` |
| 401 | `invalid_credentials` | `invalidCredentials` |
| 403 | `email_not_confirmed` | `emailNotConfirmed` |
| 403 | `mfa_required` | — (app shows the 2FA screen) |
| 403 | `forbidden` | — |
| 403 | `reauth_required` | *new* |
| 403 | `registration_disabled` | *new* |
| 403 | `account_disabled` | *new* |
| 404 | `not_found` | — |
| 409 | `email_taken` | `userExists` |
| 409 | `phone_in_use` | *new* |
| 409 | `account_exists` | *new* |
| 409 | `last_sign_in_method` | *new* |
| 409 | `mfa_already_enabled` | *new* |
| 409 | `location_exists` | *new* |
| 409 | `family_full` | *new* |
| 409 | `family_limit` (one person may create 10) | *new* |
| 422 | `invalid_field` (an asset's category field; `fields` names it as `attributes.<key>`) | *new* |
| 409 | `owner_transfer_required` | *new* |
| 409 | `reminder_changed` | *new* |
| 409 | `record_managed` (a record's expiry date cannot be changed as a reminder) | *new* |
| 409 | `last_term` | *new* |
| 422 | `use_records` (a policy sent as a reminder) | *new* |
| 413 | `file_too_large` | *new* |
| 415 | `unsupported_file_type` | *new* |
| 422 | `name_required` | `nameRequired` |
| 422 | `room_name_required` | `roomNameRequired` |
| 422 | `family_name_required` | `familyNameRequired` |
| 422 | `invite_invalid` | `inviteCodeInvalid` |
| 422 | `owner_role_locked` | `ownerRoleLocked` |
| 422 | `owner_not_removable` | `ownerNotRemovable` |
| 422 | `phone_invalid` | `phoneFormat` |
| 422 | `phone_country_unsupported` | *new* |
| 422 | `terms_required` | `termsRequired` |
| 422 | `weak_password` | `weakPassword` |
| 422 | `same_password` | `samePassword` |
| 422 | `current_password_incorrect` | `currentPasswordIncorrect` |
| 422 | `offsets_required` | `offsetsRequired` |
| 422 | `code_length` | `codeLength` |
| 422 | `code_invalid` | `codeInvalid` |
| 422 | `no_authenticator` | `noAuthenticator` |
| 429 | `rate_limited` (with `Retry-After`) | `rateLimited` |
| 500 | `internal` | — |
| 503 | `totp_unavailable` | `totpUnavailable` |
| 503 | `sms_unavailable` | *new* |
| 503 | `provider_unavailable` (Google or Microsoft cannot be reached) | *new* |
| 503 | `maintenance` (with `Retry-After`; show `message`) | *new* |

Any endpoint may return `401`, `403 mfa_required`, `429`, `500` or `503 maintenance`; these are not repeated below.
Sign-up can also answer `403 registration_disabled`, and signing in `403 account_disabled` (operator controls).

## 3. Enums and objects

| Enum | Values |
|---|---|
| `asset category` | `vehicle`, `appliance`, `electronics`, `document`, `other` |
| `reminder kind` | `insurance`, `pollution`, `amc`, `service`, `tax`, `warranty`, `registration`, `fitness`, `other` |
| `recurrence` | `none`, `monthly`, `quarterly`, `half_yearly`, `yearly` |
| `family role` | `owner`, `admin`, `member`, `viewer` |
| `document kind` | `invoice`, `warranty`, `insurance`, `manual`, `photo`, `other` |
| `notification channel` | `push`, `local`, `email`, `whatsapp` |
| `platform` | `ios`, `android` |
| `oauth provider` | `google`, `microsoft` |
| `sign-in method` | `password`, `phone`, `google`, `microsoft` |

### Session

```json
{
  "access_token": "eyJhbGciOi...",
  "token_type": "Bearer",
  "expires_in": 900,
  "refresh_token": "rt_9f3c...",
  "mfa_required": false,
  "user": { "…": "User" }
}
```

### User

```json
{
  "id": "7b0f6c1e-4d2a-4f0b-9c58-2f6a1d9e0a11",
  "email": "asha@example.com",
  "email_verified": true,
  "display_name": "Asha Rao",
  "phone": "+919812345678",
  "phone_verified": true,
  "avatar_url": "https://files.example/…signed",
  "timezone": "Asia/Kolkata",
  "locale": "en",
  "has_password": true,
  "sign_in_methods": ["password", "phone", "google"],
  "terms_version": "2026-01",
  "active_family_id": "c2a7…"
}
```

`email` and `phone` can each be `null` (a mobile-number account starts with no email). A `phone` or Google email in this
object has been proved to belong to the user; check `email_verified` before trusting any other email.

### Family, Member, Invite

```json
{ "id": "c2a7…", "name": "Rao Home", "owner_id": "7b0f…", "my_role": "owner", "member_count": 3 }
```
```json
{ "user_id": "7b0f…", "display_name": "Asha Rao", "role": "owner",
  "phone": "+919812345678", "avatar_url": null, "joined_at": "2026-01-04T10:00:00Z" }
```
```json
{ "code": "K7M2QX9D", "role": "member", "expires_at": "2026-12-04T09:30:00Z" }
```

### AssetCategory

```json
{
  "id": "0b9e…", "slug": "appliance-ac", "name": "Air Conditioner", "icon": "ac",
  "default_reminders": [
    { "kind": "amc", "label": "AMC", "start_months": 12, "recurrence": "yearly" },
    { "kind": "warranty", "label": "Warranty", "start_months": 12, "recurrence": "none" }
  ]
}
```

### Location (room)

```json
{ "id": "5d1c…", "name": "Kitchen", "kind": "room", "image_url": null,
  "parent_id": null, "sort_order": 0, "asset_count": 2 }
```

### Asset

`properties` is an **array** so the order the user entered survives (a Go map would re-sort it).

```json
{
  "id": "9a41…",
  "family_id": "c2a7…",
  "name": "Bedroom AC",
  "category": "appliance",
  "category_id": "0b9e…",
  "category_name": "Air Conditioner",
  "location": { "id": "5d1c…", "name": "Bedroom" },
  "brand": "Daikin",
  "model": "FTKM50",
  "serial_no": "DK-1001",
  "purchase_date": "2026-05-18",
  "purchase_price": 42500.00,
  "store": "Croma",
  "properties": [ { "label": "Tonnage", "value": "1.5 Ton" } ],
  "image_url": null,
  "created_by": "7b0f…",
  "created_at": "2026-11-27T09:30:00Z",
  "updated_at": "2026-11-27T09:30:00Z"
}
```

`category_name` is the catalog name, or the user's custom type when `category_id` is `null`.

### Reminder

```json
{
  "id": "e8d2…",
  "asset_id": "9a41…",
  "asset_name": "Bedroom AC",
  "asset_image_url": null,
  "kind": "insurance",
  "label": "Extended cover",
  "due_date": "2027-03-14",
  "recurrence": "yearly",
  "notify_offsets": [30, 7, 1],
  "provider": "Acko",
  "policy_no": "POL-77",
  "cost": 1999.00,
  "notes": null,
  "completed_at": null,
  "created_at": "2026-11-27T09:30:00Z",
  "updated_at": "2026-11-27T09:30:00Z"
}
```

`asset_name` is always filled, on every endpoint.

### Document

```json
{
  "id": "41fa…", "asset_id": "9a41…", "reminder_id": null,
  "title": "invoice.pdf", "kind": "invoice", "mime_type": "application/pdf",
  "size_bytes": 421888, "uploaded_by": "7b0f…", "created_at": "2026-11-27T09:30:00Z"
}
```

### NotificationPreferences

```json
{ "channels": ["push", "local"], "default_offsets": [30, 7, 1],
  "quiet_start": "22:00", "quiet_end": "07:00" }
```

## 4. Endpoint index

**Role** is the minimum family role. "—" means any signed-in user.

| # | Method and path | Role | Purpose |
|---|---|---|---|
| 1 | `GET /healthz` | Public | Liveness |
| 2 | `POST /auth/register` | Public | Create account |
| 3 | `POST /auth/email/verify` | Public | Confirm email |
| 4 | `POST /auth/email/resend` | Public | Resend confirmation |
| 5 | `POST /auth/login` | Public | Email + password |
| 6 | `POST /auth/refresh` | Public | New tokens |
| 7 | `POST /auth/logout` | — | End this session |
| 8 | `POST /auth/phone/send-code` | Public | Send an SMS code |
| 9 | `POST /auth/phone/verify` | Public | Sign in with the code |
| 10 | `POST /auth/phone/register` | Public | Finish sign-up by mobile number |
| 11 | `GET /auth/oauth/{provider}/start` | Public | Begin social sign-in (browser) |
| 12 | `GET /auth/oauth/{provider}/callback` | Public | Provider returns here |
| 13 | `POST /auth/oauth/token` | Public | Exchange app code for a session |
| 14 | `POST /auth/password/forgot` | Public | Send reset code |
| 15 | `POST /auth/password/verify-code` | Public | Code → reset token |
| 16 | `POST /auth/password/reset` | Public | Set new password |
| 17 | `POST /auth/password/change` | — | Change password |
| 18 | `GET /auth/sessions` | — | List sessions |
| 19 | `DELETE /auth/sessions/others` | — | Sign out other devices |
| 20 | `POST /auth/mfa/verify` | — (limited token) | Second factor at sign-in |
| 21 | `GET /me/mfa` | — | 2FA status |
| 22 | `POST /me/mfa/totp` | — | Start enrolment |
| 23 | `POST /me/mfa/totp/{factor_id}/verify` | — | Finish enrolment |
| 24 | `DELETE /me/mfa/totp/{factor_id}` | — | Turn 2FA off |
| 25 | `GET /me` | — | Profile |
| 26 | `PATCH /me` | — | Edit profile / timezone |
| 27 | `POST /me/phone` | — | Add or change mobile number |
| 28 | `POST /me/phone/verify` | — | Confirm the number |
| 29 | `DELETE /me/phone` | — | Remove the number |
| 30 | `POST /me/email` | — | Add or change email |
| 31 | `POST /me/identities/{provider}/start` | — | Begin connecting Google or Microsoft |
| 32 | `POST /me/identities/{provider}` | — | Finish connecting |
| 33 | `DELETE /me/identities/{provider}` | — | Disconnect |
| 34 | `PUT /me/avatar` | — | Upload avatar |
| 35 | `DELETE /me` | — | Delete account |
| 36 | `GET /me/stats` | — | Profile counters |
| 37 | `GET /me/notification-preferences` | — | Read preferences |
| 38 | `PUT /me/notification-preferences` | — | Save preferences |
| 39 | `POST /me/devices` | — | Register push token |
| 40 | `DELETE /me/devices/{device_id}` | — | Unregister |
| 41 | `GET /families` | — | My families |
| 42 | `POST /families` | — | Create family |
| 43 | `PUT /me/active-family` | — | Switch family |
| 44 | `PATCH /families/{family_id}` | owner | Rename |
| 45 | `DELETE /families/{family_id}` | owner | Delete family and its data |
| 46 | `GET /families/{family_id}/members` | viewer | Members |
| 47 | `PATCH /families/{family_id}/members/{user_id}` | admin | Change role |
| 48 | `DELETE /families/{family_id}/members/{user_id}` | admin | Remove member |
| 49 | `POST /families/{family_id}/leave` | viewer | Leave |
| 50 | `POST /families/{family_id}/transfer-ownership` | owner | Hand over |
| 51 | `POST /families/{family_id}/invites` | admin | Create invite code |
| 52 | `POST /invites/accept` | — | Join with a code |
| 53 | `GET /asset-categories` | — | Appliance type catalog |
| 54 | `GET /locations` | viewer | Rooms |
| 55 | `POST /locations` | member | Create room |
| 56 | `PATCH /locations/{id}` | member | Rename room |
| 57 | `PUT /locations/order` | member | Reorder rooms |
| 58 | `PUT /locations/{id}/photo` | member | Room photo |
| 59 | `DELETE /locations/{id}` | member | Delete room |
| 60 | `GET /assets` | viewer | List assets |
| 61 | `GET /assets/{id}` | viewer | One asset |
| 62 | `POST /assets` | member | Create |
| 63 | `PUT /assets/{id}` | member | Edit |
| 64 | `DELETE /assets/{id}` | member (own) / admin | Delete |
| 65 | `PUT /assets/{id}/photo` | member | Asset photo |
| 66 | `GET /reminders` | viewer | All reminders |
| 67 | `GET /assets/{id}/reminders` | viewer | One asset's reminders |
| 68 | `POST /assets/{id}/reminders` | member | Create |
| 69 | `PUT /reminders/{id}` | member | Edit |
| 70 | `DELETE /reminders/{id}` | member | Delete |
| 71 | `POST /reminders/{id}/complete` | member | Mark done |
| 72 | `GET /assets/{id}/documents` | viewer | Documents of an asset |
| 73 | `POST /assets/{id}/documents` | member | Upload |
| 74 | `GET /documents/{id}/url` | viewer | Short-lived download URL |
| 75 | `DELETE /documents/{id}` | member | Delete |
| 76 | `GET /record-types` | — | Kinds of record and their fields |
| 77 | `GET /records` | viewer | All records, ending soonest first |
| 78 | `GET /assets/{id}/records` | viewer | An asset's records, and what is missing |
| 79 | `POST /assets/{id}/records` | member | Create with the first term |
| 80 | `GET /records/{id}` | viewer | One record |
| 81 | `PATCH /records/{id}` | member | Rename, close, reopen, change notice |
| 82 | `DELETE /records/{id}` | member | Delete |
| 83 | `POST /records/{id}/terms` | member | Renew |
| 84 | `PUT /records/{id}/terms/{term_id}` | member | Correct a term |
| 85 | `DELETE /records/{id}/terms/{term_id}` | member | Remove a term |

---

## 5. Auth

Password rule everywhere: at least 8 characters, one uppercase letter, one number.

### How accounts work

| Method | Sign up | Sign in | Proof of ownership |
|---|---|---|---|
| Email and password | `register`, then the emailed link | `login` | Email link |
| Mobile number | `send-code` → `verify` → `phone/register` | `send-code` → `verify` | SMS code |
| Google, Microsoft | First social sign-in creates the account | Same flow | The provider |

All methods return the same Session. If the account has 2FA, every method returns `mfa_required: true`.

**One person, one account.** A verified email, a verified phone and a provider identity each belong to at most one
account. An unverified email never links accounts and never blocks someone who can prove the address: when they do,
delete a never-confirmed registration, or clear the address from an account that has another way to sign in. This stops
someone holding another person's address by registering it first.

**Matching a social sign-in to an account** (look up the provider identity first; these rules apply when it is new):

| Case | Result |
|---|---|
| Google is authoritative for the address (`email_verified`, and it ends `@gmail.com` or the token has `hd`), and an account has it verified | Link it and sign in |
| Microsoft, or any other Google address, and a verified account has it | `error=account_exists`. The user signs in the old way and connects the provider from Settings |
| Otherwise | Create an account. The email is verified only in the authoritative Google case |

**Never link or identify a Microsoft user by the email claim.** A tenant administrator can set it to someone else's
address (known as nOAuth). Use `tid` + `oid` as the identity
([Microsoft guidance](https://learn.microsoft.com/en-us/entra/identity-platform/migrate-off-email-claim-authorization)).

**Provider setup.** Google: OAuth web client; scopes `openid email profile`. Microsoft: Entra app for organisational
and personal accounts, `/common/v2.0` endpoints, scopes `openid email profile`; the issuer differs per tenant, so check
it against `tid`. For both, validate the ID token's signature, issuer, audience, expiry and `nonce`.

### 1. `GET /healthz` — Public

`200` `{ "status": "ok", "version": "1.0.0" }`

### 2. `POST /auth/register` — Public

```json
{ "name": "Asha Rao", "email": "asha@example.com", "password": "Secret123",
  "accept_terms": true, "terms_version": "2026-01", "locale": "en" }
```

`201` — confirmation required (recommended):
```json
{ "email_verification_required": true, "session": null }
```
`201` — confirmation switched off:
```json
{ "email_verification_required": false, "session": { "…": "Session" } }
```

Errors: `409 email_taken` · `422 name_required`, `weak_password`, `terms_required` · `400 invalid_request` (bad email).
`email_taken` means a **verified** account holds the address. A never-confirmed registration is replaced.
Creates default notification preferences. *(supports BUG-11, BUG-12)*

### 3. `POST /auth/email/verify` — Public

The emailed link opens the app, which sends the token. The app only claims `/login-callback` today, so use
`https://docsbuddy.mytechbytes.in/login-callback?verify_token=…` or add a path to the Android and iOS link settings.

```json
{ "token": "evt_4c1b…" }
```
`200` Session. Errors: `422 code_invalid` (expired or used).

The same endpoint confirms a **changed** address (endpoint 30). Send the account's `Authorization` header then: without
it the answer is `401 unauthorized` and the link stays usable, so that a link sent to a mistyped address lets nobody in.
Another account's token gets `422 code_invalid`. The current session gets new tokens.

### 4. `POST /auth/email/resend` — Public

```json
{ "email": "asha@example.com" }
```
`202` `{ "resend_after": 60 }` — same answer whether or not the account exists.

### 5. `POST /auth/login` — Public

```json
{ "email": "asha@example.com", "password": "Secret123",
  "device": { "name": "Pixel 9", "platform": "android" } }
```

`200` Session. With 2FA enrolled, `mfa_required` is `true`: these tokens work **only** for
`/auth/mfa/verify`, `/auth/refresh` and `/auth/logout`; everything else answers `403 mfa_required`.
*(fixes BUG-06 and CR-05 on the server)*

Errors: `401 invalid_credentials` · `403 email_not_confirmed`. Rate limit per email and IP.

### 6. `POST /auth/refresh` — Public

```json
{ "refresh_token": "rt_9f3c…" }
```
`200` Session (new refresh token). Errors: `401 session_revoked`. The previous token is still accepted for 30 seconds,
so retrying after a lost answer does not sign the user out. The app must run one refresh at a time.

### 7. `POST /auth/logout`

```json
{ "device_id": "d71a…" }
```
`device_id` is optional; when sent, that push registration is removed too. `204`. *(supports BUG-10)*

### 8. `POST /auth/phone/send-code` — Public

```json
{ "phone": "+919812345678" }
```
`202` `{ "resend_after": 60, "expires_in": 300 }` — same answer for new and existing numbers. The code is 6 digits,
valid 5 minutes, stored hashed; a new code replaces the old one.

Limits, to stop abuse and SMS-pumping fraud: per number 1 a minute, 5 an hour, 10 a day; also per IP and device; send
only to allowed country codes.
Errors: `422 phone_invalid`, `phone_country_unsupported` · `503 sms_unavailable`.

### 9. `POST /auth/phone/verify` — Public

```json
{ "phone": "+919812345678", "code": "482913", "device": { "name": "Pixel 9", "platform": "android" } }
```
`200` — the number has an account:
```json
{ "signup_required": false, "session": { "…": "Session" } }
```
`200` — new number:
```json
{ "signup_required": true, "signup_token": "sut_5e0b…", "expires_in": 600 }
```
No account exists until the name and terms arrive. Errors: `422 code_length`, `code_invalid` (5 attempts, then the code
dies).

### 10. `POST /auth/phone/register` — Public

```json
{ "signup_token": "sut_5e0b…", "name": "Asha Rao", "accept_terms": true, "terms_version": "2026-01",
  "locale": "en", "device": { "name": "Pixel 9", "platform": "android" } }
```
`201` Session (`email: null`, `has_password: false`).
Errors: `422 name_required`, `terms_required`, `code_invalid` (token expired or used) · `409 phone_in_use`.

### 11. `GET /auth/oauth/{provider}/start` — Public, opened in the browser

| Query | Meaning |
|---|---|
| `redirect_uri` | `https://docsbuddy.mytechbytes.in/login-callback` or `in.mytechbytes.docsbuddy://login-callback` (allow-list) |
| `code_challenge` | PKCE S256 challenge made by the app |
| `state` | Random value, echoed back |

`302` to the provider. Errors: `400 invalid_request` (unknown provider or redirect).

### 12. `GET /auth/oauth/{provider}/callback` — Public

Called by the provider. The server validates, finds or creates the user, then:

`302` `<redirect_uri>?code=ac_81d0…&state=…`, or `?error=sign_in_failed|account_exists|registration_disabled&state=…`.

Accounts are matched by the rules in [How accounts work](#how-accounts-work). A new social user has
`terms_version: null`: the app shows the terms and records consent with endpoint 26.

### 13. `POST /auth/oauth/token` — Public

```json
{ "code": "ac_81d0…", "code_verifier": "Xr4…", "device": { "name": "iPhone", "platform": "ios" } }
```
`200` Session (may have `mfa_required: true`). The code is single use, valid 60 seconds.
Errors: `401 invalid_credentials`.

### 14. `POST /auth/password/forgot` — Public

```json
{ "email": "asha@example.com" }
```
`202` `{ "resend_after": 60 }`. **Never creates an account** and never reveals whether one exists.
Sends a 6-digit code valid 10 minutes. *(fixes CR-01)* Resetting also sets a first password on a social account.
Accounts with no verified email use their mobile number or social sign-in instead.

### 15. `POST /auth/password/verify-code` — Public

```json
{ "email": "asha@example.com", "code": "482913" }
```
`200`
```json
{ "reset_token": "rst_0ad9…", "expires_in": 600 }
```
No session is created. Errors: `422 code_length`, `code_invalid` (5 attempts, then the code dies). *(fixes BUG-04)*

### 16. `POST /auth/password/reset` — Public

```json
{ "reset_token": "rst_0ad9…", "new_password": "NewSecret1" }
```
`204`. Revokes every session. Errors: `422 weak_password`, `same_password`, `code_invalid` (token expired).

### 17. `POST /auth/password/change`

```json
{ "current_password": "Secret123", "new_password": "NewSecret1" }
```
`204`. `current_password` is mandatory. Keeps this session, revokes all others. Accounts with
`has_password: false` and a verified email set one through endpoints 14–16.
Errors: `422 current_password_incorrect`, `weak_password`, `same_password`. *(fixes BUG-07, BUG-08, CR-07)*

### 18. `GET /auth/sessions`

`200`
```json
{ "items": [ { "id": "s_1", "device": "Pixel 9", "platform": "android", "current": true,
  "signed_in_at": "2026-11-27T07:10:00Z", "last_used_at": "2026-11-27T09:30:00Z" } ] }
```

### 19. `DELETE /auth/sessions/others`

`204`. Also removes push registrations tied to those sessions.

## 6. Two-factor

### 20. `POST /auth/mfa/verify` — limited token

```json
{ "code": "123456" }
```
`200` Session with `mfa_required: false` (replaces the limited tokens).
Errors: `422 code_length`, `code_invalid`, `no_authenticator`.

### 21. `GET /me/mfa`

`200` `{ "totp": { "factor_id": "f_3a…", "enrolled_at": "2026-10-01T08:00:00Z" } }` or `{ "totp": null }`.
Only verified factors are listed.

### 22. `POST /me/mfa/totp`

Replaces any unfinished enrolment. [Re-authentication](#7-profile-and-settings) applies: send `{ "password": "…" }` if the
account has one.

`201`
```json
{ "factor_id": "f_3a…", "secret": "JBSWY3DPEHPK3PXP",
  "uri": "otpauth://totp/DocsBuddy:asha@example.com?secret=JBSWY3DPEHPK3PXP&issuer=DocsBuddy" }
```
Errors: `409 mfa_already_enabled` (turn it off first) · `503 totp_unavailable`.

### 23. `POST /me/mfa/totp/{factor_id}/verify`

```json
{ "code": "123456" }
```
`204`. Errors: `422 code_length`, `code_invalid` · `404 not_found`.

### 24. `DELETE /me/mfa/totp/{factor_id}`

`204`. Requires a full (second-factor passed) session, and [re-authentication](#7-profile-and-settings) as above.
Errors: `404 not_found`.

## 7. Profile and settings

### 25. `GET /me`

`200` User.

### 26. `PATCH /me`

```json
{ "display_name": "Asha Rao", "timezone": "Asia/Kolkata", "locale": "en", "accept_terms_version": "2026-01" }
```
`200` User. A blank `display_name` is ignored. `timezone` is an IANA name. The phone number is a way to sign in, so it
changes only through endpoints 27–29.
Errors: `400 invalid_request`.

**Re-authentication.** Endpoints that change how someone signs in (and account deletion) need proof the owner is there:
send `password` if the account has one; otherwise the session must have signed in within the last 10 minutes (a token
refresh does not count), else `403 reauth_required`. A wrong password is `422 current_password_incorrect`.
These errors are not repeated below.

### 27. `POST /me/phone`

```json
{ "phone": "+91 98123 45678", "password": "Secret123" }
```
`202` `{ "resend_after": 60, "expires_in": 300 }`. Strip spaces, dashes, dots and parentheses, then require
`^\+[1-9]\d{7,14}$`. Same SMS limits as endpoint 8.
Errors: `422 phone_invalid`, `phone_country_unsupported` · `503 sms_unavailable`.

### 28. `POST /me/phone/verify`

```json
{ "phone": "+919812345678", "code": "482913" }
```
`200` User. This number now signs in and receives WhatsApp reminders.
Errors: `422 code_length`, `code_invalid` · `409 phone_in_use`.

### 29. `DELETE /me/phone`

```json
{ "password": "Secret123" }
```
`204`. Errors: `409 last_sign_in_method`.

### 30. `POST /me/email`

```json
{ "email": "asha@example.com", "password": null }
```
`202` `{ "resend_after": 60 }`. Sends a link; the address changes when endpoint 3 receives its token. Tell the old
address when it changes.
Errors: `409 email_taken` · `400 invalid_request`.

### 31. `POST /me/identities/{provider}/start`

```json
{ "redirect_uri": "in.mytechbytes.docsbuddy://login-callback", "code_challenge": "Qm9…", "state": "st_42",
  "password": "Secret123" }
```
`200` `{ "authorization_url": "https://accounts.google.com/o/oauth2/v2/auth?…" }`. The app opens it; the browser returns
to `redirect_uri?code=lc_77a1…&state=st_42`. Nothing is linked yet.
Errors: `400 invalid_request`.

### 32. `POST /me/identities/{provider}`

```json
{ "code": "lc_77a1…", "code_verifier": "Xr4…" }
```
`200` User. Requiring the app's own session and verifier stops a stranger's link being attached to your sign-in.
Errors: `409 account_exists` (that identity belongs to another account) · `401 invalid_credentials` (bad code).

### 33. `DELETE /me/identities/{provider}`

```json
{ "password": "Secret123" }
```
`204`. Errors: `404 not_found` · `409 last_sign_in_method`.

### 34. `PUT /me/avatar`

Multipart field `file` (JPEG, PNG, WebP, HEIC, GIF; max 10 MB). `200` User.
Works without a family. Errors: `413`, `415`.

### 35. `DELETE /me`

```json
{ "password": "Secret123" }
```
`204`. [Re-authentication](#7-profile-and-settings) applies. Removes the user, sessions, devices, preferences and any
family where they are the only member, including its files.
Errors: `409 owner_transfer_required` (owns a family with other members).
*(CR-06; both app stores require this)*

### 36. `GET /me/stats`

`200` `{ "assets": 12, "reminders": 27, "documents": 14 }` — counts for the active family; open reminders only.

### 37. `GET /me/notification-preferences`

`200` NotificationPreferences. Return the defaults if none are saved.

### 38. `PUT /me/notification-preferences`

Body and `200` response: NotificationPreferences.
`default_offsets`: non-empty, 0–365, returned largest first.
Errors: `422 offsets_required` · `400 invalid_request`.

### 39. `POST /me/devices`

```json
{ "push_token": "fcm_abc…", "platform": "android", "app_version": "2.4.1+41" }
```
`200` `{ "id": "d71a…" }`. Upsert **by token alone**: a token moves to whoever registered it last. *(fixes BUG-10)*

### 40. `DELETE /me/devices/{device_id}`

`204`. Errors: `404 not_found`.

**As built** (37–40): `quiet_start` equal to `quiet_end` means no quiet hours; an empty `channels` list means no
reminders from the server. `local` is the phone's own reminder, which the server never sends. A device registration ends
with its sign-in. Errors for bad values are `400 invalid_request`.

## 8. Families

A Family also has `currency` (`"INR"`). A family has at most 8 members (an operator can change this).

A user may belong to several families; one is active. Creating or joining a family makes it active. If a user with no
family creates their first room or asset, the server creates "My Home" and makes it active. Reads return empty lists
until then. *(fixes CR-03)*

### 41. `GET /families`

`200`
```json
{ "active_family_id": "c2a7…", "items": [ { "…": "Family" } ] }
```

### 42. `POST /families`

```json
{ "name": "Rao Home" }
```
`201` Family. Errors: `422 family_name_required`.

### 43. `PUT /me/active-family`

```json
{ "family_id": "c2a7…" }
```
`204`. Errors: `404 not_found` (not a member).

### 44. `PATCH /families/{family_id}`

```json
{ "name": "Rao Family" }
```
`200` Family. Errors: `403 forbidden` · `422 family_name_required`.

### 45. `DELETE /families/{family_id}`

`204`. Deletes its rooms, assets, reminders, documents and files. Errors: `403 forbidden`.

### 46. `GET /families/{family_id}/members`

`200` `{ "items": [ { "…": "Member" } ] }`

### 47. `PATCH /families/{family_id}/members/{user_id}`

```json
{ "role": "viewer" }
```
`200` Member. `role` is `admin`, `member` or `viewer`.
Errors: `403 forbidden` · `404 not_found` · `422 owner_role_locked`. *(fixes BE-03)*

### 48. `DELETE /families/{family_id}/members/{user_id}`

`204`. Errors: `403 forbidden` · `404 not_found` · `422 owner_not_removable`.

### 49. `POST /families/{family_id}/leave`

`204`. Open to every non-owner. *(fixes BE-02)* Errors: `409 owner_transfer_required`.

### 50. `POST /families/{family_id}/transfer-ownership`

```json
{ "user_id": "91ce…" }
```
`200` Family. The former owner becomes `admin`. Errors: `403 forbidden` · `404 not_found`.

### 51. `POST /families/{family_id}/invites`

```json
{ "role": "member" }
```
`201` Invite. Code: 8 characters from `ABCDEFGHJKLMNPQRSTUVWXYZ23456789`, generated with `crypto/rand`, single use,
expires in 7 days. Errors: `403 forbidden`.

### 52. `POST /invites/accept`

```json
{ "code": "K7M2QX9D" }
```
`200` Family (the one joined, now active). Upper-case and trim the code. If already a member, keep the existing role
and do not consume the invite. Rate limit attempts. *(fixes BE-04)*
Errors: `422 invite_invalid` (unknown, used or expired).

## 9. Categories and rooms

**As built**, categories are a tree and say which extra fields to ask for. Operators change them in the dashboard, so the
app should build its form from this answer:

```json
{ "id": "0b9e…", "parent_id": "11aa…", "slug": "vehicle-car", "name": "Car", "icon": "car",
  "fields": [ { "id": "…", "category_id": "…", "key": "fuel_type", "label": "Fuel", "data_type": "choice",
                "choices": ["Petrol", "Diesel"], "unit": null, "is_required": false, "sort_order": 20, "is_active": true } ],
  "default_reminders": [] }
```

`fields` already includes the group's. `data_type` is `text`, `number`, `money`, `date`, `boolean` or `choice`. Groups
(`parent_id: null`) are in the list too. `default_reminders` are the tasks a new asset starts with
(`{ id, kind: "service", label, start_months, recurrence }`), and `record_types` the papers that suit it
(`{ record_type_id, slug, is_expected }`).

### 53. `GET /asset-categories`

`200` `{ "items": [ { "…": "AssetCategory" } ] }`. Seed it from the old `0005_asset_categories.sql`:
five group rows (`vehicle` … `other`) and the typed rows (`vehicle-car`, `appliance-ac` …). The app derives the group
from the text before the first `-` in `slug`. Cacheable (`ETag`).

### 54. `GET /locations`

`200` `{ "items": [ { "…": "Location" } ] }`, ordered by `sort_order`, then name.

### 55. `POST /locations`

```json
{ "name": "Study" }
```
Find-or-create, ignoring case: `201` Location when created, `200` Location when it already existed.
Errors: `422 room_name_required`.

### 56. `PATCH /locations/{id}`

```json
{ "name": "Home office" }
```
`200` Location. Errors: `409 location_exists` · `422 room_name_required`. *(fixes CR-10)*

### 57. `PUT /locations/order`

```json
{ "location_ids": ["5d1c…", "a0b3…", "77de…"] }
```
`204`. Apply in one transaction; list index becomes `sort_order`. Errors: `404 not_found`.

### 58. `PUT /locations/{id}/photo`

Multipart field `file`, same limits as the avatar. `200` Location.

### 59. `DELETE /locations/{id}`

`204`. Assets stay, with no room. *(new feature)*

## 10. Assets

**As built:**

- An Asset also has `custom_type` and `attributes`, an object of the category's fields, such as
  `{ "registration_no": "KA01AB1234" }`.
- Send `attributes` on create and edit. On edit, leaving it out keeps what is stored and `{}` clears it; values of
  fields the new category does not have are dropped.
- `category_id` is `null` when only the group is known; `custom_type` then names it.
- With `seed_reminders`, the asset starts with its category's **tasks** (rules below). No insurance or warranty is
  made up from the purchase date: expected ones show as missing (endpoint 78).
- `amc_due_date` creates an AMC **record** ending that day, with or without `seed_reminders`.
- The answer to `POST /assets` is `{ asset, reminders, records }`.
- Deleting hides the asset; it and its files are removed for good after 30 days. The same holds for documents.

### 60. `GET /assets`

`200` `{ "items": [ { "…": "Asset" } ] }`, oldest first. Search is done in the app.

### 61. `GET /assets/{id}`

`200` Asset. Errors: `404 not_found`.

### 62. `POST /assets`

```json
{
  "name": "Bedroom AC",
  "category": "appliance",
  "category_id": "0b9e…",
  "custom_type": null,
  "location_name": "Bedroom",
  "brand": "Daikin",
  "model": "FTKM50",
  "serial_no": "DK-1001",
  "purchase_date": "2026-05-18",
  "purchase_price": 42500.00,
  "store": "Croma",
  "properties": [ { "label": "Tonnage", "value": "1.5 Ton" } ],
  "seed_reminders": true,
  "amc_due_date": null
}
```
Only `name` and `category` are required. Send `category_id` for a catalog type, or `custom_type` for the user's own.
`location_name` is find-or-created.

`201`
```json
{ "asset": { "…": "Asset" }, "reminders": [ { "…": "Reminder" } ] }
```
With `seed_reminders`, the server creates the type's default reminders **in the same transaction**
([rules](#13-server-rules)).
Errors: `422 name_required` · `400 invalid_request` (negative or non-numeric price, unknown category).

### 63. `PUT /assets/{id}`

Same body as create, without `seed_reminders` and `amc_due_date`. Every field is replaced;
`"location_name": null` removes the asset from its room. *(fixes BUG-16)*

`200` Asset. Errors: `404 not_found` · `422 name_required`.

### 64. `DELETE /assets/{id}`

`204`. Deletes reminders, document rows **and stored files** (queue file deletion; retry until it succeeds).
A `member` may delete only assets they created. Errors: `403 forbidden` · `404 not_found`. *(fixes CR-08)*

### 65. `PUT /assets/{id}/photo`

Multipart field `file`. `200` Asset. Delete the replaced file.

## 11. Reminders

**As built**, a reminder is a date something is due, of two sorts. This replaces parts of 66–71 below.

| | A **task** | A record's **expiry** |
|---|---|---|
| Made by | Endpoint 68, or a new asset | The server, from the record's newest term |
| `kind` | `service` | The record type's slug: `insurance`, `pollution`, `amc`... |
| `record_id` | `null` | The record |
| `provider`, `policy_no`, `cost` | `null` | The newest term's, read only |
| Edit (69) | Everything | Only `notify_offsets` and `notes` |
| Delete (70), complete (71) | Yes | `409 record_managed`: renew or close the record |

- Sending `provider`, `policy_no` or `cost`, or a record's kind, to 68 or 69 answers `422 use_records`.
- `notify_offsets: null` means the person's `default_offsets` (endpoint 38).
- Changing a date does not clear its notification log: the log is keyed by date, so the new date is told afresh.
- Completing (71) also accepts `cost`. A date can be completed only once, even if the task is moved back to it.

### 66. `GET /reminders`

| Query | Default | Meaning |
|---|---|---|
| `status` | `open` | `open`, `completed`, `all` |
| `due_before` | none | `YYYY-MM-DD` |

`200` `{ "items": [ { "…": "Reminder" } ] }`, soonest first. **No 365-day limit by default.** *(fixes BUG-20)*

### 67. `GET /assets/{id}/reminders`

Same query and response as above, for one asset.

### 68. `POST /assets/{id}/reminders`

```json
{ "kind": "insurance", "label": "Extended cover", "due_date": "2027-03-14", "recurrence": "yearly",
  "notify_offsets": [30, 7, 1], "provider": "Acko", "policy_no": "POL-77", "cost": 1999.00, "notes": null }
```
`kind` and `due_date` are required. A blank `label` becomes the kind's name. `notify_offsets: null` means the user's
defaults; `[]` means never notify.

`201` Reminder. Errors: `404 not_found` · `400 invalid_request`.

### 69. `PUT /reminders/{id}`

Same body. `200` Reminder. Changing `due_date` or offsets clears this reminder's sent-notification log.

### 70. `DELETE /reminders/{id}`

`204`. Soft delete (`deleted_at`).

### 71. `POST /reminders/{id}/complete`

```json
{ "due_date": "2027-03-14" }
```
`due_date` is the occurrence the user saw; it stops a double tap or a second family member completing twice.

`200`
```json
{
  "completion": { "reminder_id": "e8d2…", "due_date": "2027-03-14",
                  "completed_by": "7b0f…", "completed_at": "2026-11-27T09:30:00Z" },
  "reminder": { "…": "Reminder, with the next due_date, or completed_at set for a one-off" }
}
```
Errors: `404 not_found` · `409 reminder_changed`. *(fixes BE-01, BE-05, BUG-35)*

## 12. Documents

**As built:** a document may also name a record's term (`record_term_id`, in the upload and the answer) instead of a
`reminder_id`, not both. `kind` also allows `certificate` and `policy`, and download addresses are `GET /v1/files/{id}?expires=…&signature=…` on this server, needing no sign-in.

### 72. `GET /assets/{id}/documents`

`200` `{ "items": [ { "…": "Document" } ] }`, newest first. The app filters by `reminder_id` itself.

### 73. `POST /assets/{id}/documents`

Multipart:

| Field | Required | Notes |
|---|---|---|
| `file` | yes | Max 25 MB. PDF, JPEG, PNG, WebP, HEIC, GIF, DOC, DOCX, XLS, XLSX, TXT |
| `kind` | no | default `other` |
| `title` | no | default: file name |
| `reminder_id` | no | must belong to this asset |

`201` Document. Detect the type from the content, not the header. One file per request.
Errors: `404 not_found` · `413 file_too_large` · `415 unsupported_file_type`.

### 74. `GET /documents/{id}/url`

`200`
```json
{ "url": "https://files.example/…signed", "expires_at": "2026-11-27T09:45:00Z" }
```
Valid 15 minutes. The app opens it, or downloads it to share.

### 75. `DELETE /documents/{id}`

`204`. Soft delete the row first, then remove the file in the background. Errors: `404 not_found`.

---

## Records (76–85)

A **record** is something an asset holds that runs out ("Papers & policies" in the app). Each period of it is a
**term**; renewing adds one, so the history stays.

```json
POST /v1/assets/{id}/records
{ "record_type": "insurance", "title": "Car insurance", "notify_offsets": [30, 7],
  "term": { "valid_from": "2026-04-12", "provider": "Acko", "reference_no": "POL-77", "cost": 12999.00,
            "attributes": { "insured_value": 450000 }, "notes": null } }
```

`record_type` is a slug or id. `title` defaults to the type's name. In a term, leaving `valid_to` **out** uses the
type's usual length (a year from 12 April ends 11 April); `null` means it never ends. Renewing (83) takes a term and
starts it the day after the current one ends. Correcting (84) replaces every field of the term, except that `valid_from`
and `attributes` are kept when left out.

```json
201
{ "id": "…", "asset_id": "…", "asset_name": "My car",
  "record_type": { "id": "…", "slug": "insurance", "name": "Insurance", "icon": "shield" },
  "title": "Car insurance", "status": "valid", "days_left": 135,
  "current_term": { "id": "…", "record_id": "…", "valid_from": "2026-04-12", "valid_to": "2027-04-11", "…": "…" },
  "terms": [ "…newest first" ], "reminder_id": "…", "notify_offsets": [30, 7],
  "closed_at": null, "created_at": "…", "updated_at": "…" }
```

| `status` | Meaning |
|---|---|
| `valid` | Runs beyond the notice period, or never ends |
| `expiring_soon` | Ends within the earliest notice (30 days if none) |
| `expired` | Ended before today, in the user's time zone |
| `closed` | No longer renewed (`PATCH { "closed": true }`; renewing reopens it) |
| `missing` | Has no term |

`GET /assets/{id}/records` answers `{ "items": [Record], "missing": [record type] }`; `missing` lists the types the
category expects that the asset does not hold. `GET /records` lists the active family's, ending soonest first. A record
keeps at least one term (`409 last_term`). Deleting hides it for 30 days; its documents stay on the asset.
Errors: `404 not_found` · `403 forbidden` · `400 invalid_request` · `422 invalid_field`.

## 13. Server rules

### Permissions

Supabase enforced these with row-level security. In Go, **every query must be scoped by family membership**; put it in
one middleware or repository helper and test it per endpoint.

| Action | viewer | member | admin | owner |
|---|:-:|:-:|:-:|:-:|
| Read family data | ✓ | ✓ | ✓ | ✓ |
| Create and edit rooms, assets, reminders, documents | | ✓ | ✓ | ✓ |
| Delete own asset | | ✓ | ✓ | ✓ |
| Delete anyone's asset | | | ✓ | ✓ |
| Invite, change roles, remove members | | | ✓ | ✓ |
| Rename, delete, transfer the family | | | | ✓ |

Nobody can demote or remove the owner.

### Default reminders (endpoint 62)

1. Base date = `purchase_date`, else today in the user's timezone.
2. For each entry in the category: due = base + `start_months`.
3. If the entry is `amc` and `amc_due_date` was sent, use that date.
4. Otherwise a one-off whose date is not after today is skipped; a recurring one advances until it is after today.
5. If `amc_due_date` was sent and the category has no AMC entry, add a yearly `AMC`.
6. Use the user's `default_offsets`. *(fixes BUG-22)*

### Completing and date maths

- One-off: set `completed_at`.
- Recurring: advance by 1, 3, 6 or 12 months **at least once, and until the date is after today**.
- Month ends clamp (31 Aug + 6 months = 28 Feb) and must not drift: keep the original day (`anchor_day`).
  Go's `time.AddDate` overflows into the next month, so write this function yourself and test it.
- Write a completion row and clear the notification log for the reminder.
- Do date arithmetic on calendar dates, not 24-hour durations.

### Files

- Private object storage (S3, R2, GCS or MinIO); keys under `{family_id}/…`; never trust a client path.
- `image_url`, `avatar_url` and `asset_image_url` in responses are **absolute signed URLs** (suggested life: 1 hour).
- Sanitise file names to `[A-Za-z0-9._-]`.

### Security basics

- Passwords: bcrypt or Argon2id. Store refresh, reset, invite and verification secrets hashed.
- Encrypt TOTP secrets at rest. Accept one time step either side.
- Rate limit: login, register, the password and SMS endpoints, MFA verify and invite accept.
- Generate every code and token with `crypto/rand`; compare in constant time.
- Never log passwords, codes, tokens or file contents.

## 14. Background jobs

**As built:**

- Reminders go to every family member by their `channels`: `email` to a verified address, `whatsapp` to a verified
  number, and `push` only when an operator has turned reminders by push on (off by default, as the app also reminds
  locally).
- A date is told on each of its `notify_offsets` and on the day itself; an empty list means never. Sending starts at
  09:00 on the person's clock (an operator setting) and waits out quiet hours. Text is English.
- A reminder push carries `{ "type": "reminder", "family_id", "asset_id", "reminder_id", "payload": "asset/<id>" }`.
- The sync push has `"table"` as one of `assets`, `locations`, `documents`, `records`, `reminders`. Changes close
  together are combined, so treat it as "something changed" and refresh.

Not public endpoints. These replace the three Edge Functions.

| Job | Trigger | Behaviour |
|---|---|---|
| Sync push | After a create, update or delete of assets, reminders or documents | Silent FCM data message to the other members' devices; drop tokens FCM reports as dead |
| Email reminders | Hourly; send at 09:00 in each user's timezone | Open reminders whose days-left is in `notify_offsets` or is 0, to members with `email` enabled and a verified email |
| WhatsApp reminders | Same | Members with `whatsapp` enabled and a verified phone; use an approved Meta template |
| File cleanup | Queue | Remove files of deleted assets, documents and replaced photos |

Sync push payload (the app refreshes when any arrives):

```json
{ "data": { "type": "sync", "table": "asset_dates", "family_id": "c2a7…" },
  "android": { "priority": "high" },
  "apns": { "headers": { "apns-priority": "5", "apns-push-type": "background" },
            "payload": { "aps": { "content-available": 1 } } } }
```

Make senders idempotent: insert a log row keyed by `(reminder_id, user_id, channel, due_date, offset_days)` before
sending. Honour quiet hours.

## 15. Database

There is no data to migrate. The sign-in tables are written out in [api-auth-schema.sql](api-auth-schema.sql). For the
rest, the old schema is a useful starting point:

```bash
git show 98481a7:supabase/all_migrations.sql > schema_from_supabase.sql
```

| Table | Change from the Supabase version |
|---|---|
| `users` | No `auth.users` reference. `email` nullable, unique only when verified; `phone` unique when set. Add `password_hash` (nullable), `email_verified_at`, `phone_verified_at`, `active_family_id`, `terms_version`, `terms_accepted_at` |
| `auth_identities` | **New**: `user_id`, `provider`, `subject` (unique per provider; Google `sub`, Microsoft `tid:oid`) |
| `oauth_flows`, `rate_limits` | **New**: see [api-auth-schema.sql](api-auth-schema.sql) |
| `sessions` | **New**: refresh token hash, device, platform, `mfa_passed_at`, expiry, revoked |
| `one_time_tokens` | **New**: purpose (email link, SMS code, sign-up, reset, OAuth code), target, hash, expiry, attempts |
| `mfa_factors` | **New**: encrypted secret, `verified_at` |
| `user_devices` | Unique on `fcm_token` alone; add `session_id` |
| `families`, `family_members`, `family_invites` | Keep; hash invite codes |
| `locations` | Add unique `(family_id, lower(name))` |
| `asset_categories` | Keep, with seed rows |
| `assets` | Make `custom_type` and `properties` (a JSON array) real columns instead of `metadata` |
| `asset_dates` | Add `anchor_day`. (The API calls these reminders) |
| `reminder_completions` | **New**: history |
| `documents` | Keep |
| `notification_prefs` | Keep |
| `notification_log` | Key as in section 14 |
| `sync_state` | Drop; the app never used it |

Drop every RLS policy and `auth.uid()` function; the Go code replaces them.

## 16. Changes needed in the app

Follow [backends.md](backends.md): add `BackendKind.api`, an HTTP client with token refresh, `ApiBackend`, and one
`Api…Repository` per interface.

| Repository method | Endpoint |
|---|---|
| **Auth** `signUp` · `signInWithPassword` · `signOut` | 2 · 5 · 7 |
| `signInWithGoogle` / `signInWithMicrosoft` | 11 → 12 → 13 |
| *new* `sendPhoneCode` · `verifyPhoneCode` · `completePhoneSignUp` | 8 · 9 · 10 |
| *new* change number or email, connect accounts | 27–30 · 31–33 |
| `sendPasswordResetCode` · `verifyResetCode` · `updatePassword` | 14 · 15 · 16 (change screen: 17) |
| `isSignedIn`, `authStateChanges`, `callbackFailures` | Local: stored session, refresh results, deep-link errors |
| **Security** `status` · `enrollTotp` · `verifyTotp` · `disableTotp` | 21 · 22 · 23 · 24 |
| `needsMfaChallenge` · `verifyMfaChallenge` | `mfa_required` from the session · 20 |
| `currentSession` · `signOutOtherDevices` | 18 · 19 |
| **Profile** `get` · `update` · `setAvatar` · `syncTimezone` | 25 · 26 · 34 · 26 |
| **Notification prefs** `get` · `update` | 37 · 38 |
| **Device** `registerPushToken` | 39 |
| **Family** `currentFamily` · `createFamily` · `members` | 41 · 42 · 46 |
| `updateMemberRole` · `removeMember` · `leaveFamily` | 47 · 48 · 49 |
| `createInvite` · `acceptInvite` · `currentUserId` | 51 · 52 · stored session user |
| **Catalog** `categories` · `locations` · `createLocation` | 53 · 54 · 55 |
| `updateLocation` · `reorderLocations` · `setLocationImage` | 56 · 57 · 58 |
| `assets` · `asset` · `addAsset` · `updateAsset` | 60 · 61 · 62 · 63 |
| `deleteAsset` · `setAssetImage` · `resolveImageUrl` | 64 · 65 · none (URLs arrive signed) |
| `upcomingReminders` · `remindersFor` | 66 · 67 |
| *new* record types, records and their terms | 76 · 77–82 · 83–85 |
| `addReminder` · `updateReminder` · `deleteReminder` · `completeReminder` | 68 · 69 · 70 · 71 |
| **Documents** `forAsset` · `countAll` · `upload` | 72 · 36 · 73 |
| `viewUrl` · `download` · `delete` | 74 · 74 then fetch · 75 |

The interfaces or screens must change where the contract differs from today:

| Change | Why |
|---|---|
| Stop seeding default reminders in `AssetEditorController`; pass `seed_reminders` and `amc_due_date` | Otherwise reminders are created twice |
| Add `changePassword(current, fresh)` to `AuthRepository` | Endpoint 17 needs both in one call |
| Keep `reset_token` between the code and new-password screens; no session until sign-in | Endpoint 15 |
| Treat an `mfa_required` session as "signed in, not verified" | Existing 2FA screen keeps working |
| Pass `due_date` to `completeReminder` | Endpoint 71 |
| Handle OAuth deep links and PKCE yourself (`app_links`) | `supabase_flutter` did this |
| In the Google and Microsoft consoles, set the redirect URI to endpoint 12 | It points at Supabase today |
| Add `unregister` to `DeviceRepository`; reset all user data on sign-out | BUG-05, 09, 10 are app-side too |
| Hide the Apple button and switch Microsoft on (`FEATURE_MICROSOFT_SIGN_IN`). Keep `signInWithApple` until the iOS question in section 17 is settled | Chosen sign-in methods |
| Add mobile-number screens: number, code, then name and terms for new users | Endpoints 8–10 |
| Make `Profile.email` nullable; Settings, Profile and Change Password must cope without it, and hide Change Password when there is none | Mobile-number accounts |
| Replace the free phone field in Edit profile with verify-by-code | Endpoints 27, 28 |
| Ask for the Terms after a first social sign-in | `terms_version: null` |
| Add "Connected accounts" to Settings | Needed when Microsoft answers `account_exists` |
| Handle `reauth_required` by asking the user to sign in again | Re-authentication |
| Add the new `FailureReason` values, with text in all six languages | Section 2 |
| `DocumentMeta.storagePath`: remove it or leave it empty | The API never exposes paths |
| Map the `properties` array to the model's map in order | Section 3 |
| New screens: check-your-email, delete account, transfer ownership | Endpoints 2, 35, 50 |

Store tokens in the existing `SecureStore`. Keep `supabase_flutter` until the last repository has moved.

## 17. Decisions for you

| Question | Assumed here |
|---|---|
| Mobile number: SMS code only, or number and password? | SMS code only |
| SMS provider and countries | Not chosen; India (`+91`) only at first. OTP texts to Indian numbers need DLT registration (business, sender ID, message template), so start early |
| iOS sign-in | **Open.** [App Review guideline 4.8](https://developer.apple.com/app-store/review/guidelines/#login-services) requires apps with Google or Microsoft sign-in to also offer a login that limits data to name and email and lets the email stay private. Email and mobile sign-in do not trigger it, and do not appear to satisfy it. Before an App Store release, add Sign in with Apple (`apple` as a third provider, same endpoints) or leave social sign-in off iOS |
| Require email confirmation for password accounts? | Yes |
| Which object storage and email service? | Any S3-compatible store; Resend, as before |
| Keep one currency (₹)? | Yes, no currency field |
| Allow other file types for documents? | Only the list in endpoint 73 (the app accepts any file today) |
