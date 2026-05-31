# Substitute Scheduling — IAM Module

A Ruby on Rails 8 **API-only** application implementing the *Identity, Access
Control and Communication Management Module* (namespace `Iam`) for a
multi-tenant SaaS substitute-scheduling product.

> **Stack note:** the project report specified Ruby 3.2 / Rails 7.1 / PostgreSQL 15 /
> Redis 7 / Sidekiq 7. Per request, every dependency is pinned to its **latest
> stable** release instead (see table below). Sidekiq + Redis are retained over
> Rails 8's default Solid Queue, matching the report's required architecture.

- **Ruby**: 3.4.5 (see `.ruby-version`)
- **Rails**: 8.0.x (API-only, `config.load_defaults 8.0`)
- **Database**: PostgreSQL 17 (with `citext` extension)
- **Cache / queue**: Redis 8 + Sidekiq 8
- **Auth**: JWT (HS256) access + hashed, rotating refresh tokens; bcrypt password hashing

All module code lives under the `Iam` namespace
(`app/models/iam`, `app/controllers/iam`, `app/jobs/iam`, `app/mailers/iam`,
`lib/iam`). HTTP routes are served under `/api/v1`.

---

## Architecture notes

- **Multi-tenancy** is row-scoped. Every tenant-scoped table carries `tenant_id`.
  Request/job tenant context lives in the `Current` `ActiveSupport::CurrentAttributes`
  class. The `Iam::TenantScoped` concern adds a fail-closed default scope and
  `with_tenant`/`unscoped_for_system` helpers.
- **Controllers** route to the `Iam` module: a URL like `/api/v1/users` maps to
  `Iam::UsersController` via `scope module: :iam` in `config/routes.rb`.
- **RBAC** grid is seeded into the database and memoized in-memory by
  `Iam::PermissionChecker` (warmed at boot in `config/initializers/permission_grid.rb`).

---

## Local setup (without Docker)

Prerequisites: Ruby 3.4.5, PostgreSQL 17, Redis 8.

```bash
# 1. Install dependencies
bundle install

# 2. Configure environment
cp .env.example .env
# edit .env — set JWT_SECRET and DB credentials

# 3. Create, migrate and seed the database
bin/rails db:create
bin/rails db:migrate
bin/rails db:seed

# 4. Start Redis (in another terminal, if not already running)
redis-server

# 5. Start Sidekiq (in another terminal)
bundle exec sidekiq -C config/sidekiq.yml
# or: bin/sidekiq -C config/sidekiq.yml

# 6. Start the API server
bin/rails s
```

The API is then available at `http://localhost:3000`.
The Sidekiq web UI is mounted at `http://localhost:3000/sidekiq`.

---

## Docker setup

```bash
docker compose up --build
```

This starts `db` (Postgres 17), `redis` (Redis 8), `web` (Puma, runs
`db:prepare` on boot) and `sidekiq`. The API is exposed on
`http://localhost:3000`.

To seed inside the container:

```bash
docker compose exec web bundle exec rails db:seed
```

---

## Demo credentials (after `db:seed`)

| Role           | Email                        | Password       | Tenant slug      |
| -------------- | ---------------------------- | -------------- | ---------------- |
| platform_admin | `ops@netgym.com`             | `Password123!` | `system`         |
| tenant_admin   | `priya@stmarys-school.in`    | `Password123!` | `stmarys-school` |
| coordinator    | `coordinator@stmarys-school.in` | `Password123!` | `stmarys-school` |
| teacher        | `asha@stmarys-school.in`     | `Password123!` | `stmarys-school` |

---

## Sample request — login

```bash
curl -s -X POST http://localhost:3000/api/v1/auth/login \
  -H 'Content-Type: application/json' \
  -d '{
        "email": "priya@stmarys-school.in",
        "password": "Password123!",
        "tenant_slug": "stmarys-school"
      }'
```

Response (`200 OK`):

```json
{
  "access_token": "eyJ...",
  "refresh_token": "eyJ...",
  "expires_in": 1800,
  "user": { "id": 2, "email": "priya@stmarys-school.in", "full_name": "Priya Sharma" }
}
```

Use the access token on subsequent requests:

```bash
curl -s http://localhost:3000/api/v1/users \
  -H "Authorization: Bearer <access_token>"
```

---

## API endpoints

All endpoints are under `/api/v1` and exchange JSON.

| Method | Path                          | Description                              | Access            |
| ------ | ----------------------------- | ---------------------------------------- | ----------------- |
| POST   | `/auth/login`                 | Authenticate, returns token pair + user  | public            |
| POST   | `/auth/refresh`               | Rotate refresh token, returns new pair   | public            |
| POST   | `/auth/logout`                | Revoke a refresh token (`204`)           | public            |
| POST   | `/auth/password_reset`        | Request reset (always `204`)             | public            |
| PUT    | `/auth/password_reset/:token` | Complete reset                           | public            |
| GET    | `/users`                      | List users (paginated, filter)           | admins            |
| POST   | `/users`                      | Invite user (`201`)                      | admins            |
| PATCH  | `/users/:id`                  | Update user                              | admins            |
| DELETE | `/users/:id`                  | Deactivate user                          | admins            |
| GET    | `/roles`                      | List roles                               | authenticated     |
| GET    | `/audit_logs`                 | List audit logs (paginated, filter)      | admins            |
| GET    | `/audit_logs.csv`             | Streamed CSV export                      | admins            |
| GET    | `/users.csv`                  | Streamed CSV export                      | admins            |
| GET    | `/notifications`              | Current user's notifications             | authenticated     |
| PUT    | `/notifications/:id`          | Mark notification read                   | authenticated     |
| GET    | `/dashboard/summary`          | Aggregate counts                         | admins            |
| GET    | `/reports/failed_logins`      | Failed-login summary + per-user          | admins            |

**Pagination**: query params `page` (1-indexed) and `per_page` (default 25,
max 100); list responses include `meta: { total_count, total_pages, current_page }`.

---

## Notes

- Ruby 3.4.5 is pinned; adjust `.ruby-version` / `Gemfile` if your toolchain differs.
- Secrets are read from the environment (`JWT_SECRET`, DB/Redis vars). See
  `.env.example`. Rails encrypted credentials are not required.
