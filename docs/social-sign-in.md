# Social sign-in: Google, Apple and Microsoft

How the three buttons on Sign in / Sign up work now, and what to set up for each. The providers are configured on
`docsbuddy-server`, not in the app: the app holds no client id or secret.

> **Status:** Google and Microsoft work through the server. The **Apple** and **Microsoft** buttons are off in a build
> until its flag is set (`FEATURE_APPLE_SIGN_IN`, `FEATURE_MICROSOFT_SIGN_IN`; see [feature-flags.md](feature-flags.md)).
> Nothing has been tried against the live providers; the flow is covered by the server's tests and a stand-in provider.

## How it works

1. The person taps a button. The app makes a random secret (a PKCE verifier), keeps it, and opens the **system browser** at
   the server: `GET /api/v1/app/auth/oauth/{provider}/start` with the secret's hash (`challenge`), a `state` and the
   app's return address (`redirect`).
2. The server checks `redirect` against `APP_REDIRECT_URIS` (a short list; anything else is refused with 400) and sends
   the browser to the provider.
3. The provider sends the browser back to the server's callback, `<APP_ORIGIN>/api/v1/auth/oauth/{provider}/callback`
   (`APP_ORIGIN` is the server's web address). The server signs the person in (or makes the account, or asks to link one with the same email), then sends the browser
   to the app's address with a **one-time code**: `in.mytechbytes.docsbuddy://login-callback?code=…&state=…`.
4. The operating system opens the app (the scheme is registered in `AndroidManifest.xml` and `Info.plist`). The app checks
   `state`, and exchanges the code and its verifier for tokens at `POST /api/v1/app/auth/oauth/token`.
5. If the person has two-step sign-in, has to accept the terms, or the email matches an existing account, the return
   carries `status` and a `flow` token for the next step instead of a code (`docs/MOBILE_API.md` in `docsbuddy-server`).

The code lives for a short time in Redis, works once, and is useless without the verifier, so another app that sees the
return address cannot use it.

## What to set up

### On the server

| Provider | Settings (in `backend-java/.env`) |
|---|---|
| Google | `GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET` |
| Microsoft | `MICROSOFT_CLIENT_ID`, `MICROSOFT_CLIENT_SECRET`, optionally `MICROSOFT_TENANT` |
| Apple | `APPLE_CLIENT_ID`, `APPLE_TEAM_ID`, `APPLE_KEY_ID`, `APPLE_PRIVATE_KEY` |
| All | `APP_REDIRECT_URIS` includes `in.mytechbytes.docsbuddy://login-callback` (the default) |

Each provider is offered only when all its values are set.

### At each provider

Register a **web** application whose redirect address is the server's callback:

- Google: Cloud Console → APIs & Services → Credentials → OAuth client ID (Web application). Authorised redirect URI:
  `<APP_ORIGIN>/api/v1/auth/oauth/google/callback`. Configure the consent screen with the scopes `openid`, `email`,
  `profile`.
- Microsoft: Entra admin centre → App registrations → New registration → Web. Redirect URI:
  `<APP_ORIGIN>/api/v1/auth/oauth/microsoft/callback`. Make a client secret and copy its **value**.
- Apple: a Services ID whose return URL is `<APP_ORIGIN>/api/v1/auth/oauth/apple/callback`, and a Sign in with Apple
  key (`.p8`). The server makes Apple's client secret from the key itself.

Apple does not accept `localhost` return addresses, so test Apple on a deployed server.

## In the app

- The custom scheme `in.mytechbytes.docsbuddy` is registered for Android and iOS. The `https://docsbuddy.mytechbytes.in/login-callback`
  App Link is also declared; the app uses the custom scheme, which needs no domain files.
- `lib/core/data/api/oauth_browser.dart` opens the browser and waits for the return link (`app_links`).
- A button's flag is in `lib/core/features/app_feature.dart`.

## Test every provider

1. Tap the button; the browser should open the provider's page, not an error from the server (a 400 means the return
   address is not in `APP_REDIRECT_URIS`).
2. Sign in there; the app should come back to the front and show the dashboard.
3. Try an email that already has a password account: the app should ask for the password to link them.
4. Cancel at the provider: the app should return to Sign in with a message, not hang.

## Troubleshooting

| Symptom | Likely cause |
|---|---|
| The browser shows a 400 from the server | The app's return address is not in `APP_REDIRECT_URIS` |
| The provider says the redirect URI does not match | The provider's registered address differs from `<APP_ORIGIN>/api/v1/auth/oauth/<provider>/callback` |
| The browser stays on a page after signing in | The OS did not hand the scheme to the app: check the scheme in `Info.plist` / `AndroidManifest.xml` |
| The app says the sign-in expired | More than a few minutes passed between the browser and the exchange, or the code was used twice |
| The button does nothing | The provider's settings are missing on the server, or its flag is off in the build |
