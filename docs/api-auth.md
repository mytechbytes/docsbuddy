# Authentication in the Go API

How sign-in works inside the Go server. All of it is built in `../docsbuddy-server`, except real email and text message
senders and push device registration.

The requests, responses and error codes are in [api-reference.md](api-reference.md) (endpoints 2–33 and 35). The
tables are in [api-auth-schema.sql](api-auth-schema.sql). Methods: email and password, mobile number (SMS code),
Google, Microsoft, with optional TOTP two-factor.

## 1. Libraries

| Need | Choice |
|---|---|
| Router | `net/http` `ServeMux` (Go 1.22+ handles `"POST /auth/login"` and `{id}`) |
| Database | `github.com/jackc/pgx/v5` |
| Migrations | `github.com/pressly/goose/v3` |
| Access tokens | `github.com/golang-jwt/jwt/v5` |
| Passwords | `golang.org/x/crypto/argon2` |
| OAuth and ID tokens | `golang.org/x/oauth2`, `github.com/coreos/go-oidc/v3/oidc` |
| TOTP | the server's own `internal/totp` (RFC 6238, tested with its published values) |
| Random, hashing, encryption | `crypto/rand`, `crypto/sha256`, `crypto/hmac`, `crypto/cipher` |

## 2. Layout

```
cmd/api/main.go            config, wiring, graceful shutdown
internal/httpx/            router, middleware, error envelope, JSON
internal/auth/             one file per flow: password, phone, oauth, mfa, session, reset
internal/auth/token/       access and refresh tokens, one-time codes
internal/user/             profile, sign-in methods, account deletion
internal/notify/           email and SMS senders behind interfaces
internal/store/            SQL, one file per table
migrations/                goose files, starting from api-auth-schema.sql
```

Handlers decode and validate; services hold the rules; only `store` runs SQL.

## 3. Configuration

Read from the environment. **Refuse to start** if anything required is missing; never fall back to a fake.

| Variable | Meaning |
|---|---|
| `APP_ENV` | `development` or `production` |
| `DATABASE_URL` | PostgreSQL |
| `PUBLIC_BASE_URL` | Builds provider callback URLs |
| `APP_REDIRECT_URIS` | Exact allow-list for returning to the app |
| `JWT_SIGNING_KEY`, `JWT_KEY_ID` | Ed25519 private key and its id |
| `CODE_HMAC_KEY` | 32 bytes, for short codes |
| `TOTP_ENC_KEY` | 32 bytes, AES-256-GCM. Changing it is not supported yet |
| `GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET` | Google |
| `MICROSOFT_CLIENT_ID`, `MICROSOFT_CLIENT_SECRET` | Microsoft (the secret expires; diary it) |
| `EMAIL_SENDER` | Only `console` exists (development). A real provider will need its own key and sender |
| `SMS_SENDER` | `console` (development) or `none`. A real provider will need keys and, in India, DLT ids |
| `SMS_ALLOWED_COUNTRIES` | Start with `+91` |

Development may use senders that print codes to the console. The server must refuse that setting when
`APP_ENV=production`.

## 4. Sessions and tokens

**Access token.** JWT signed with EdDSA, 15 minutes. Claims: `sub` (user), `sid` (session), `iss`, `aud`, `iat`, `exp`;
header `kid`. Accept only EdDSA: pass `jwt.WithValidMethods([]string{"EdDSA"})`.

**Load the session row on every request** and reject it if revoked or expired. It is one primary-key read, and it makes
"sign out other devices" and password reset take effect at once.

**Refresh token.** 32 random bytes, base64url, prefixed `rt_`. Store SHA-256 only. Lifetime 30 days, extended on each
use. Rotate on every refresh, inside one transaction with the row locked (`select … for update`):

| The presented token's hash matches | Action |
|---|---|
| `refresh_hash`, session live | Move it to `previous_refresh_hash`, set `rotated_at`, issue a new one |
| `previous_refresh_hash`, within 30 s of `rotated_at` | A retry after a lost answer: issue a new one, leaving `previous_refresh_hash` and `rotated_at` as they are |
| `previous_refresh_hash`, later than that | Theft: revoke the session, `401 session_revoked` |
| Nothing | `401 session_revoked` |

A retry inside the 30 seconds replaces the token issued just before it, so **the app must run only one refresh at a
time** and keep the newest answer.

**Two-factor gate.** A session is limited when the user has a verified factor and `mfa_passed_at` is null. Limited
sessions reach only `/auth/mfa/verify`, `/auth/refresh` and `/auth/logout`. Evaluate this per request, so turning 2FA
on also challenges the user's other sessions. The session that enrols is marked as passed.

**Re-authentication.** For endpoints that change sign-in methods or delete the account: if the user has a password,
require it; otherwise require `authenticated_at` within 10 minutes. Refreshing does not move `authenticated_at`.

**Revoking** a session sets `revoked_at` and deletes its `user_devices` rows. Password reset revokes all sessions;
password change and "sign out others" keep the current one.

## 5. Passwords

- Rule: at least 8 characters, one uppercase letter, one number. Also cap at 128 characters.
- Argon2id, 19 MiB memory, 2 iterations, parallelism 1, 16-byte salt, 32-byte key
  ([OWASP minimum](https://cheatsheetseries.owasp.org/cheatsheets/Password_Storage_Cheat_Sheet.html)). Measure on
  the real server and raise if it can afford it.
- Store the PHC string (`$argon2id$v=19$m=19456,t=2,p=1$salt$hash`) so settings can change; rehash at sign-in.
- Compare with `subtle.ConstantTimeCompare`.
- Unknown email or no password: verify against a fixed dummy hash, then answer `invalid_credentials`. Timing then does
  not reveal which accounts exist.
- Limit how many hashes run at once, or a burst of logins exhausts memory.

## 6. Codes and tokens

| Purpose | Form | Lives | Stored as | Table |
|---|---|---|---|---|
| `email_verify` | 32 bytes, in a link | 24 h | SHA-256 | `one_time_tokens` |
| `sms_sign_in`, `phone_change` | 6 digits | 5 min | HMAC | `one_time_tokens` |
| `phone_sign_up` | 32 bytes | 10 min | SHA-256 | `one_time_tokens` |
| `password_code` | 6 digits | 10 min | HMAC | `one_time_tokens` |
| `password_reset` | 32 bytes | 10 min | SHA-256 | `one_time_tokens` |
| `oauth_code`, `identity_link` | 32 bytes | 60 s | SHA-256 | `one_time_tokens` |
| Provider `state` | 32 bytes | 10 min | SHA-256 | `oauth_flows` |
| Refresh token | 32 bytes | 30 days | SHA-256 | `sessions` |

- **Six-digit codes need a key.** A plain hash of a million possibilities is reversed instantly. Store
  `HMAC-SHA256(CODE_HMAC_KEY, purpose | target | code)`.
- Generate digits with `crypto/rand.Int`, keeping leading zeros.
- **Count the attempt first**, atomically:
  `update … set attempts = attempts + 1 where id = $1 and consumed_at is null and attempts < max_attempts and expires_at > now() returning secret_hash`.
  No row means `code_invalid`.
- **Consume once:** `update … set consumed_at = now() where id = $1 and consumed_at is null returning id`.
- Delete expired rows daily (`one_time_tokens`, `oauth_flows`, `rate_limits`).

## 7. Flows

Wrap each multi-step change in one transaction. Let the unique indexes settle races: translate a violation into
`email_taken`, `phone_in_use` or `account_exists`.

**Email sign-up.** Validate, then delete any never-confirmed registration for the address that has never had a session, insert the user without
`email_verified_at`, insert default notification preferences, create an `email_verify` token and send the link.
Verifying sets `email_verified_at` and returns a session.

**Mobile number.** `send-code` checks the country and limits, stores the HMAC and sends. `verify` consumes it: a known
number gets a session; a new one gets a `phone_sign_up` token. `phone/register` consumes that token and creates the user.
No user exists before the terms are accepted.

**Google and Microsoft.**

1. `start`: check `redirect_uri` against the allow-list. Create `state`, `nonce` and a PKCE verifier; save an
   `oauth_flows` row; redirect to the provider.
2. `callback`: delete the flow row with `returning` (single use). Exchange the code with the verifier. Verify the ID
   token and compare `nonce`.
3. Find `(provider, subject)` in `auth_identities`; otherwise apply the matching rules in the reference
   ([How accounts work](api-reference.md#how-accounts-work)).
4. Create an `oauth_code` token holding the app's code challenge; redirect to the app.
5. `token`: check `SHA256(code_verifier)` against the challenge, consume, create the session.

Connecting an account is the same, with `link_user_id` set: the callback issues an `identity_link` token, and
`POST /me/identities/{provider}` inserts the identity only for that signed-in user.

The browser flow is not bound to a cookie, so the app must also check that the returned `state` is the one it sent.

**Microsoft needs different issuer checks.** Its multi-tenant discovery document names the issuer as a template:

```go
const common = "https://login.microsoftonline.com/common/v2.0"

ctx = oidc.InsecureIssuerURLContext(ctx, "https://login.microsoftonline.com/{tenantid}/v2.0")
provider, err := oidc.NewProvider(ctx, common)
// ...
verifier := provider.Verifier(&oidc.Config{ClientID: clientID, SkipIssuerCheck: true})
idToken, err := verifier.Verify(ctx, raw)
// then, REQUIRED because the library no longer checks it:
//   tid is a UUID, and idToken.Issuer == "https://login.microsoftonline.com/" + tid + "/v2.0"
```

Test that a token with a wrong issuer is rejected. Identify the user by `tid:oid`, never by email.

**Password reset.** `forgot` always answers `202`; send only when a verified account has the address, and send in the
background so the response time is the same. `verify-code` exchanges the code for a `password_reset` token. `reset`
consumes it, stores the hash and revokes every session.

**Two-factor.** Enrolling stores an encrypted, unverified secret (replacing an unfinished one). Use 6 digits, 30-second
steps, one step of drift either side. Accept a step only if it is greater than `last_used_step`, and update that in the
same statement. `verify` at sign-in sets `mfa_passed_at` and rotates tokens.

There are no recovery codes yet, so a lost authenticator locks the account. Decide on recovery codes or a support
process before release; the app and the API would both need new endpoints.

**Account deletion.** Re-authenticate; refuse if the user owns a family that has other members; delete in one
transaction and queue the files for removal.

## 8. Rate limits

Fixed windows in `rate_limits`; answer `429` with `Retry-After`. These are starting values.

| Action | Per | Limit |
|---|---|---|
| Send SMS | number | 1/min, 5/hour, 10/day |
| Send SMS | IP | 20/hour |
| Send SMS | everyone | a daily spending cap, with an alert |
| Login | email | 10 per 15 min |
| Login, register | IP | 30 per 15 min |
| Send email (forgot, resend) | address | 1/min, 5/hour |
| Check a code | token | 5 attempts |
| Check a code | target | 10 per hour, across new codes |
| 2FA verify | user | 10 per 15 min |
| Invite accept | user | 10/hour |

Take the client IP from the proxy header only when the request came from your own proxy.

## 9. Middleware order

`recover` → request ID → access log (no bodies, no `Authorization`, no query strings on auth routes) → body size limit
→ rate limit → authenticate → two-factor gate → family permission → handler.

Also: HTTPS only, server timeouts set, `Cache-Control: no-store` on every auth response.

## 10. Build order

1. Project skeleton, config, migrations, error envelope, `/healthz`.
2. Sessions, email sign-up and login, refresh, logout, `GET /me`. The app can sign in at this point.
3. Password reset and change; sessions list and sign-out-others.
4. Google, then Microsoft, then connecting accounts.
5. Mobile number (once the SMS provider and DLT registration are ready).
6. Two-factor, account deletion, push device registration.

## 11. Tests that must exist

Run them against a real PostgreSQL.

- A revoked session is refused on the next request.
- Refresh: rotation, retry inside 30 s, reuse after 30 s revokes.
- A limited (2FA) session reaches nothing but the three allowed endpoints; signing in again asks again.
- Every code: expiry, sixth attempt, second use, replaced code.
- `forgot` and `resend` answer the same for known and unknown addresses.
- Registering an address someone else never confirmed does not give either person the other's account.
- OAuth: unknown `state`, reused callback, wrong `nonce`, wrong verifier, redirect not on the list.
- Microsoft: wrong issuer rejected; a matching email never links.
- Removing the last sign-in method is refused.
- Two simultaneous sign-ups with one number create one account.
- Nothing secret appears in the logs.
