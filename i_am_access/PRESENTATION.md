# Project Presentation — Identity, Access Control & Communication Management Module

> A viva-ready walkthrough: what the module does, how it is built, how every
> requirement is satisfied, and the questions an examiner is likely to ask.

---

## 1. One-line summary

A **multi-tenant SaaS security backend** (Rails 8, API-only) that handles **who you are**
(authentication), **what you may do** (role-based access control), **which organisation's
data you see** (tenant isolation), **how the system talks to users** (async notifications &
email), and **a tamper-evident record of everything** (audit logging) — for a Rule-Based
Automated Substitute Scheduling System.

---

## 2. Technology stack (and why)

| Layer | Choice | Why |
|-------|--------|-----|
| Language / framework | **Ruby 3.4.5 / Rails 8 (API-only)** | Convention-over-configuration, fast to build secure REST APIs |
| Database | **PostgreSQL 17** | Relational integrity, `citext` (case-insensitive email), `inet`, `jsonb`, check constraints |
| Auth tokens | **JWT (HS256)** | Stateless access tokens; no server session store needed |
| Password hashing | **BCrypt** | Industry-standard adaptive hashing (`has_secure_password`) |
| Cache / queue | **Redis 8 + Sidekiq 8** | Background processing of notifications, emails, audit writes |
| Abuse protection | **rack-attack** | IP/credential throttling on auth endpoints |

All module code lives under the **`Iam`** namespace (`app/models/iam`, `app/controllers/iam`,
`app/jobs/iam`, `lib/iam`). HTTP routes are served under `/api/v1`.

---

## 3. Architecture — the big picture

```
Client ──HTTP /api/v1──▶ Rails API (thin controllers)
                           │
        ┌──────────────────┼─────────────────────┐
        ▼                  ▼                       ▼
  Service objects     RBAC engine            Tenant scope
  (lib/iam)           (PermissionChecker)    (TenantScoped concern)
  TokenIssuer         in-memory grid,        fail-closed default_scope
  TokenVerifier       warmed at boot         on Current.tenant
  PolicyResolver
        │
        ▼
   Sidekiq jobs (async) ──▶ Notifications, Emails, Audit log writes
        │
        ▼
   PostgreSQL (users, roles, permissions, tenants, notifications, audit_logs, tokens)
```

**Design principles applied:**
- **Thin controllers** — they authenticate, authorize, delegate, render. Logic lives in
  service objects (`lib/iam`) and models.
- **Service layer** — `TokenIssuer`, `TokenVerifier`, `PolicyResolver`, `PermissionChecker`.
- **Policy/authorization layer** — every protected action calls `authorize!(resource, action)`.
- **Modular & namespaced** — everything under `Iam::`.

---

## 4. Feature walkthrough (mapped to the synopsis)

### 4.1 Authentication
- **Registration / invite + email verification** — admins invite users (`POST /users`).
  The new user is created in an **`invited` (email-unverified)** state and is emailed a
  **one-time verification / set-password token** (async, via Sidekiq). When they open the
  link and set a password, the token is consumed and the account is **activated**
  (`invited → active`) — successfully using a token sent to that mailbox *is* the email
  verification. Only then can the user log in. (See §5.1 for the full flow.)
- **Secure login** (`POST /auth/login`) — verifies email + password (BCrypt) + tenant slug.
- **JWT generation** — `TokenIssuer` mints an HS256 access token (30-min TTL) carrying
  `sub`, `tenant_id`, `roles`, `jti`, `iat`, `exp`.
- **JWT validation** — `TokenVerifier` decodes with the algorithm **hard-pinned to HS256**
  (rejects `alg: none` and any other algorithm — a classic JWT attack).
- **Refresh tokens** — stored **hashed (SHA-256)**, single-use, rotated on every refresh
  (`POST /auth/refresh`), 14-day TTL.
- **Logout** (`POST /auth/logout`) — revokes the refresh token; idempotent.
- **Password reset** — two-step: request (`POST /auth/password_reset`, always returns 204 to
  prevent user enumeration) → complete (`PUT /auth/password_reset/:token`).
- **Account lockout** — 5 failed attempts → account `locked` (HTTP 423); counter resets on
  success or admin reactivation.

### 4.2 Identity management
- Create / invite, update, **activate**, **deactivate** (soft — status flips to `deactivated`
  and refresh tokens are revoked), and a **self-service profile** (`GET/PATCH /me`).
- User statuses: `invited → active → locked / deactivated`.

### 4.3 Role-Based Access Control (RBAC)
- **Roles**: `platform_admin`, `tenant_admin`, `scheduling_coordinator`, `teacher`.
- **Permissions** are `(resource, action, scope)` tuples, e.g. `user:create:same_tenant`.
- **Grid** (role → permitted resource:action) is seeded into the DB and **loaded into memory
  once at boot** by `PermissionChecker`, so authorization checks never hit the database.
- **Authorization** — controllers call `authorize!("user","create")`; a denial raises
  `Forbidden` (HTTP 403) **and records a `permission.denied` audit event**.
- **Admin APIs** (platform_admin): create/update roles, list permissions, and
  grant/revoke a permission on a role — the in-memory grid is rebuilt live on every change.

### 4.4 Tenant isolation (multi-tenancy)
- **Row-scoped**: every tenant-owned table carries `tenant_id`.
- The **`TenantScoped` concern** adds a `default_scope` that filters by `Current.tenant`, and
  **fails closed** — if no tenant is set it raises `TenantNotSet` rather than leaking all rows.
- Tenant context is taken from the **JWT on every request** and the tenant must be `active`.
- A cross-tenant id returns **404** (not 403) so attackers can't even confirm an id exists.
- Background jobs set the tenant explicitly (`with_tenant`) or bypass via `unscoped_for_system`.

### 4.5 Access control & anti-privilege-escalation
- Every protected endpoint is guarded by an RBAC check.
- Data visibility is restricted by tenant **and** role.
- `tenant_admin` is scoped to `same_tenant`; only `platform_admin` holds `any_tenant`
  (cross-tenant) permissions — so a tenant admin cannot reach into another tenant.

### 4.6 Communication management
- **In-app notifications** created on system events (e.g. account invited) via the
  `NotificationDispatchJob` Sidekiq worker.
- **Email** (invitation / password-reset) sent asynchronously via mailer jobs on the
  dedicated `mailers` queue.
- **Redis + Sidekiq** drive all async work; four prioritised queues
  (`critical`, `default`, `mailers`, `low`).
- Users read/mark their own notifications (`GET /notifications`, `PUT /notifications/:id`).

### 4.7 Audit & logging
- **Append-only** `audit_logs` table — updates/deletes raise `ReadOnlyRecord`.
- Captures auth events (`login.success/failure`, `account.locked`), authorization denials
  (`permission.denied`), and activity (`user.invited`, `role.updated`, `password.reset`,
  `tenant.created`, …) with IP, user-agent, and a JSONB `metadata` payload.
- Written asynchronously (`AuditWriterJob`, `critical` queue) so logging never blocks or
  breaks the request path.
- Admins can **list, filter, and export to CSV**; `/reports/failed_logins` and
  `/dashboard/summary` are built on the trail.

---

## 5. End-to-end system flow (the "login" story for viva)

```
1. POST /auth/login {email, password, tenant_slug}
2. Find active tenant by slug  ──▶  404 if missing
3. Find user within that tenant; BCrypt-verify password
      ├─ wrong  ▶ increment failed_logins, maybe lock (423), audit login.failure
      └─ locked ▶ 423 account_locked
4. Issue tokens: HS256 access JWT + hashed rotating refresh token
5. Audit login.success (async, Sidekiq → critical queue)
6. Return {access_token, refresh_token, expires_in, user}

On every later request:
  Bearer token ▶ TokenVerifier (HS256 only) ▶ load user (must be active)
  ▶ resolve tenant from JWT (must be active) ▶ set Current.tenant/user
  ▶ controller authorize!(resource, action) against in-memory grid
       └─ deny ▶ audit permission.denied + 403
  ▶ all queries auto-scoped to the tenant ▶ render JSON
```

---

## 5.1 User onboarding & email-verification flow (signup story for viva)

This is the "what happens when a new user joins?" answer.

```
1. Admin invites a user:  POST /api/v1/users {email, full_name, role}
2. System creates the user with status = "invited"  (email NOT yet verified)
   └─ issues a one-time, SHA-256-hashed verification/set-password token (1h TTL)
   └─ enqueues:  AccountActivationMailerJob  (Sidekiq, "mailers" queue)
   └─ enqueues:  NotificationDispatchJob     (in-app "account.invited" notice)
   └─ audits:    user.invited
3. User receives the email and opens the verification link (carries the RAW token).
4. User submits a password:  PUT /api/v1/auth/password_reset/:token {password}
   └─ token is validated (exists, not used, not expired) and then marked used
   └─ password is set (BCrypt), failed-login counter cleared
   └─ status flips  invited → active   ←─ THIS is the email verification + activation
   └─ audits:    account.activated
5. The account is now active → the user can log in (POST /auth/login).
```

**Why it's secure:** the token is single-use, time-limited, and stored only as a SHA-256
digest (the raw value lives only in the email). An `invited` user is refused at login until
verified, so an unverified email can never obtain tokens.

---

## 6. Database schema (8 core tables)

`tenants`, `users`, `roles`, `permissions`, `user_roles`, `role_permissions`,
`notifications`, `audit_logs` — plus `refresh_tokens` and `password_reset_tokens`.

Highlights to mention:
- `users.email` is **`citext`** with a **unique index per tenant** (`tenant_id, email`).
- **Check constraints** enforce valid statuses/scopes at the DB level.
- **Foreign keys** everywhere; **GIN index** on `audit_logs.metadata` for JSONB queries.
- Tokens store only a **SHA-256 digest**, never the raw value.

---

## 7. Security highlights (great viva talking points)

1. **JWT algorithm pinning** — prevents `alg:none` / algorithm-confusion attacks.
2. **Hashed, single-use, rotating refresh tokens** — limits blast radius if one leaks.
3. **Fail-closed tenant scoping** — a missing tenant context errors, never leaks data.
4. **No user enumeration** — login and password-reset give generic responses.
5. **Cross-tenant access returns 404** — no id-guessing oracle.
6. **Account lockout + rack-attack throttling** — brute-force defence at two layers.
7. **Append-only audit trail** — tamper-evident security record.
8. **Least privilege** — `same_tenant` vs `any_tenant` permission scopes.

---

## 8. My contribution (started from a ~50–70% codebase)

I performed a **gap analysis**, then fixed and extended without rewriting working code.

**Critical bugs found & fixed (features that were silently broken):**
- Refresh token was returned as an array → login/refresh/logout now work.
- Audit pipeline had mismatched method signatures → **audit logs now actually persist**.
- Invite and password-reset never issued a token / called mailer jobs wrong → **verification & reset emails now work**.
- **Email-verification loop didn't close** — an `invited` user who set their password stayed
  `invited` and could never log in; now consuming the emailed token **activates** the account.
- `csv` is not a default gem on Ruby 3.4 → app failed to boot; added it.
- `respond_to` isn't available in API-only mode → CSV/JSON exports now work.

**New features added:**
- Self-service profile (`/me`), role/permission admin API, tenant CRUD API, rack-attack
  rate limiting, and a full RSpec suite.

**Result:** **115 tests, 0 failures** on the target stack (Ruby 3.4.5 / Rails 8 / PG 17).

---

## 9. Testing

- **RSpec + FactoryBot + DatabaseCleaner**, ~115 examples.
- Coverage: auth flows, lockout, JWT, RBAC allow/deny, tenant isolation, users CRUD,
  notifications, audit read/export, roles/permissions admin, tenant CRUD, and the Sidekiq
  jobs (audit writer, notification dispatch, mailer jobs).
- Run: `RAILS_ENV=test bundle exec rspec` → `115 examples, 0 failures`.

---

## 10. Likely viva questions & crisp answers

**Q. What is multi-tenancy and how did you implement it?**
One application instance serves many organisations; data is isolated per tenant. I use
**row-level** tenancy — a `tenant_id` column plus a fail-closed `default_scope` driven by the
JWT's tenant claim.

**Q. Why JWT and how do you keep it secure?**
Stateless auth — the token itself carries identity, so no session store. Security: HS256
signature verified on every request, algorithm pinned, short 30-min expiry, and refresh
tokens that are hashed, single-use and rotated.

**Q. How does RBAC work and why is it in memory?**
Roles map to `(resource, action, scope)` permissions. The grid is read once at boot into a
memoized structure, so each authorization check is an O(1) set lookup with no DB round-trip.

**Q. How do you prevent privilege escalation / cross-tenant access?**
Permission **scopes** (`same_tenant` vs `any_tenant`) — only platform_admin is cross-tenant.
Every query is tenant-scoped, and an out-of-tenant id returns 404, not 403.

**Q. Why Sidekiq/Redis for notifications and audit?**
They are side-effects that shouldn't slow or break the API request. Offloading them to
background workers keeps responses fast and makes auditing resilient (it never breaks login).

**Q. What makes the audit log trustworthy?**
It's **append-only** — the model blocks updates/deletes — so records can't be altered after
the fact.

**Q. What happens on 5 failed logins?**
The account is locked (HTTP 423); even a correct password is refused until an admin
reactivates or the user resets their password — both clear the counter.

**Q. How does a new user sign up and verify their email?**
An admin invites them; they're created as `invited` (email-unverified) and emailed a
one-time, hashed, 1-hour token. Opening the link and setting a password consumes the token
and flips the account to `active` — that successful token use *is* the email verification.
Until then they can't log in. (Tokens are single-use, time-limited, stored only as a SHA-256
digest.)

**Q. Why invite-based instead of open self-registration?**
It's a multi-tenant B2B system — every user must belong to a tenant (school), so accounts are
provisioned by that tenant's admin rather than created by anonymous strangers. This also
prevents spam/unauthorised tenant access by design.

**Q. How do you stop user enumeration?**
Login returns a generic `invalid_credentials` for unknown email vs wrong password, and the
password-reset request always returns 204 regardless of whether the email exists.
