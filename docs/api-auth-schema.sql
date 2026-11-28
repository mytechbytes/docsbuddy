-- Sign-in tables for the DocsBuddy Go API (PostgreSQL 16 or later).
-- Design: api-auth.md. Contract: api-reference.md.
-- Secrets are never stored readable: see "Codes and tokens" in api-auth.md.

begin;

create table users (
  id                 uuid primary key default gen_random_uuid(),
  email              text,
  email_verified_at  timestamptz,
  phone              text,                       -- E.164; stored only once proved by SMS
  phone_verified_at  timestamptz,
  password_hash      text,                       -- Argon2id PHC string; null = no password
  display_name       text not null default '',
  avatar_key         text,                       -- object-storage key
  timezone           text not null default 'UTC',
  locale             text not null default 'en',
  terms_version      text,
  terms_accepted_at  timestamptz,
  active_family_id   uuid,                       -- add the foreign key with the families tables
  created_at         timestamptz not null default now(),
  updated_at         timestamptz not null default now(),
  constraint users_email_form   check (email is null or (email = lower(btrim(email)) and email <> '')),
  constraint users_phone_form   check (phone is null or phone ~ '^\+[1-9][0-9]{7,14}$'),
  constraint users_email_proof  check (email_verified_at is null or email is not null),
  constraint users_phone_proof  check ((phone is null) = (phone_verified_at is null)),
  constraint users_terms        check ((terms_version is null) = (terms_accepted_at is null))
);

-- One account per proved address or number.
create unique index users_verified_email on users (email) where email_verified_at is not null;
create unique index users_phone          on users (phone) where phone is not null;
-- At most one registration waiting for confirmation per address.
create unique index users_pending_email  on users (email) where email_verified_at is null and password_hash is not null;
create index users_email                 on users (email) where email is not null;

create table auth_identities (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references users (id) on delete cascade,
  provider    text not null check (provider in ('google', 'microsoft')),
  subject     text not null,                     -- Google "sub"; Microsoft "tid:oid"
  email       text,                              -- shown in Settings; never used to find the account
  created_at  timestamptz not null default now(),
  unique (provider, subject),
  unique (user_id, provider)
);

create table sessions (
  id                     uuid primary key default gen_random_uuid(),
  user_id                uuid not null references users (id) on delete cascade,
  refresh_hash           bytea not null unique,
  previous_refresh_hash  bytea,
  rotated_at             timestamptz,
  device_name            text,
  platform               text check (platform in ('ios', 'android')),
  ip                     inet,
  authenticated_at       timestamptz not null default now(),  -- last proof of identity (re-authentication rule)
  mfa_passed_at          timestamptz,
  created_at             timestamptz not null default now(),
  last_used_at           timestamptz not null default now(),
  expires_at             timestamptz not null,
  revoked_at             timestamptz,
  revoke_reason          text
);

create index sessions_live     on sessions (user_id) where revoked_at is null;
create index sessions_previous on sessions (previous_refresh_hash) where previous_refresh_hash is not null;

create table one_time_tokens (
  id            uuid primary key default gen_random_uuid(),
  purpose       text not null check (purpose in (
                  'email_verify', 'sms_sign_in', 'phone_change', 'phone_sign_up',
                  'password_code', 'password_reset', 'oauth_code', 'identity_link')),
  user_id       uuid references users (id) on delete cascade,
  target        text,                            -- email or phone the code was sent to
  secret_hash   bytea not null,
  attempts      int not null default 0,
  max_attempts  int not null default 5,
  payload       jsonb not null default '{}',
  expires_at    timestamptz not null,
  consumed_at   timestamptz,
  created_at    timestamptz not null default now()
);

-- A new code replaces the old one: consume the old row in the same transaction.
create unique index one_time_tokens_active on one_time_tokens (purpose, target)
  where consumed_at is null and target is not null;
create index one_time_tokens_lookup  on one_time_tokens (purpose, secret_hash) where consumed_at is null;
create index one_time_tokens_expiry  on one_time_tokens (expires_at);

-- A social sign-in or account connection that is in the browser right now.
create table oauth_flows (
  state_hash              bytea primary key,     -- hash of the state we send to the provider
  provider                text not null check (provider in ('google', 'microsoft')),
  nonce                   text not null,
  provider_code_verifier  text not null,         -- PKCE between this server and the provider
  app_redirect_uri        text not null,
  app_state               text not null,
  app_code_challenge      text not null,         -- PKCE between the app and this server
  link_user_id            uuid references users (id) on delete cascade,  -- set when connecting an account
  expires_at              timestamptz not null,
  created_at              timestamptz not null default now()
);

create table mfa_factors (
  id                 uuid primary key default gen_random_uuid(),
  user_id            uuid not null references users (id) on delete cascade,
  type               text not null default 'totp' check (type = 'totp'),
  secret_ciphertext  bytea not null,             -- AES-256-GCM
  secret_nonce       bytea not null,
  key_version        smallint not null,
  last_used_step     bigint,                     -- stops a code being used twice
  verified_at        timestamptz,
  created_at         timestamptz not null default now(),
  unique (user_id, type)
);

create table user_devices (
  id            uuid primary key default gen_random_uuid(),
  user_id       uuid not null references users (id) on delete cascade,
  session_id    uuid not null references sessions (id) on delete cascade,
  fcm_token     text not null unique,            -- a phone belongs to whoever registered it last
  platform      text not null check (platform in ('ios', 'android')),
  app_version   text,
  last_seen_at  timestamptz not null default now()
);

create index user_devices_user on user_devices (user_id);

create table rate_limits (
  key           text not null,                   -- e.g. "sms:hour:+919812345678"
  window_start  timestamptz not null,
  count         int not null default 1,
  primary key (key, window_start)
);

commit;
