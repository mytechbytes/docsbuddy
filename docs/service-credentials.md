# Service credentials — step-by-step

How to obtain the secrets the **server** needs for what the app asks of it, and where they go. They belong to
`docsbuddy-server` (its `backend-java/.env`, or the environment of the deployment); the Flutter app never sees them.

| Secret | Setting on the server | From |
|---|---|---|
| Firebase service account (push) | `FCM_SERVICE_ACCOUNT_JSON` | Firebase Console |
| Outgoing mail (reminders, reset and invitation emails) | `SMTP_HOST`, `SMTP_PORT`, `SMTP_USERNAME`, `SMTP_PASSWORD`, `MAIL_FROM` | Any SMTP service |
| Google, Microsoft, Apple sign-in | see [social-sign-in.md](social-sign-in.md) | Each provider's console |

> ⚠️ Never commit any of these values.

WhatsApp reminders are not offered: the server has no WhatsApp sender yet.

---

## 1. `FCM_SERVICE_ACCOUNT_JSON` (push)

You need the **same Firebase project** that produced the app's
`android/app/google-services.json` (Project settings → General shows the
package `in.mytechbytes.docsbuddy`). If you don't have one yet:

1. Go to <https://console.firebase.google.com> → **Add project** (Analytics
   optional) → inside it **Add app → Android**, package
   `in.mytechbytes.docsbuddy`, download `google-services.json` and replace
   `android/app/google-services.json`.

Get the service account JSON:

2. Firebase Console → ⚙️ **Project settings → Service accounts** tab.
3. Under **Firebase Admin SDK**, click **Generate new private key** →
   **Generate key**. A file like `docsbuddy-xxxxx-firebase-adminsdk-….json`
   downloads. Treat it like a password.
4. Make sure the FCM v1 API is on: the link on that same page ("Manage
   service account permissions") opens Google Cloud — or directly visit
   **APIs & Services → Enabled APIs** for the project and confirm
   **Firebase Cloud Messaging API** is enabled (it is by default on new
   projects; enable it if not).

Give it to the server as the whole JSON, in one line or in base64:

```sh
# backend-java/.env
FCM_SERVICE_ACCOUNT_JSON=<the JSON>
```

Restart the server and its worker. Without this setting the server sends nothing by push.

**Verify:** sign in on a phone, then change a reminder from another signed-in device of the same family; the first phone
should refresh by itself. The server's log shows an FCM send, and a phone Firebase no longer knows is removed from the
server's list.

## 2. Outgoing mail

The server sends the reminders, the password-reset email (a link and a six-digit code) and the invitation email (a link
and an eight-character code) through SMTP. Any provider works; sign up, verify the sending domain, and make SMTP
credentials:

```sh
# backend-java/.env
SMTP_HOST=smtp.example.com
SMTP_PORT=587
SMTP_USERNAME=…
SMTP_PASSWORD=…
MAIL_FROM=DocsBuddy <reminders@yourdomain>
```

The from-address must be on the verified domain. Locally, `make up` starts Mailpit, which catches every email at
<http://localhost:8225> instead of sending it.

**Verify:** register or use "Forgot password" in the app; the email should arrive with the code. For a reminder, add one
due tomorrow and wait for the worker's next run after 09:00 local time.
