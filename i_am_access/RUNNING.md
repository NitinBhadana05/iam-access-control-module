# Running this project

Identity, Access Control & Communication Management Module — a Rails 8 **API-only**
app. Stack: **Ruby 3.4.5 · Rails 8 · PostgreSQL 17 · Redis 8 · Sidekiq 8 · JWT/BCrypt**.

There are two ways to run it:

- **Option A — Docker Compose** (everything in containers): simplest, no local Ruby needed.
- **Option B — Local** (Ruby via RVM + a Postgres container + local Redis): what the test
  suite was verified against on this machine.

---

## Prerequisites

| Tool | Version | Notes |
|------|---------|-------|
| Ruby | 3.4.5 | via RVM: `rvm install 3.4.5` |
| PostgreSQL | 17 | local install or a Docker container |
| Redis | 8 | local install or Docker |
| Docker | any recent | for Option A, or just for the DB in Option B |

---

## Option A — Docker Compose (full stack)

The repo ships a `docker-compose.yml` with `db` (Postgres 17), `redis` (Redis 8),
`web` (Puma, runs `db:prepare` on boot) and `sidekiq`.

```bash
cd i_am_access
docker compose up --build
```

API → http://localhost:3000 · Sidekiq UI → http://localhost:3000/sidekiq

Seed demo data inside the container:

```bash
docker compose exec web bundle exec rails db:seed
```

> ⚠️ **Port note:** the `db` service publishes host port **5432**. If you already run a
> local PostgreSQL on 5432, either stop it first or edit the `db` port mapping in
> `docker-compose.yml` (e.g. `"5544:5432"`) before `docker compose up`.

Tear down:

```bash
docker compose down          # keep data
docker compose down -v       # also delete the pg_data volume
```

---

## Option B — Local (Ruby + Postgres container + Redis)

### 1. Start Postgres 17 (container) and Redis

```bash
# Postgres 17 on host port 55432 (avoids clashing with any local 5432 cluster)
docker run -d --name iam_test_pg \
  -e POSTGRES_PASSWORD=postgres -e POSTGRES_USER=postgres \
  -p 55432:5432 postgres:17

# Redis (skip if one is already running on :6379)
docker run -d --name iam_redis -p 6379:6379 redis:8
# (or use a locally-installed redis-server)
```

### 2. Install Ruby + gems

```bash
cd i_am_access
rvm use 3.4.5
bundle install
```

### 3. Environment variables

```bash
export DATABASE_HOST=127.0.0.1
export DATABASE_PORT=55432
export DATABASE_USERNAME=postgres
export DATABASE_PASSWORD=postgres
export REDIS_URL=redis://localhost:6379/0
export JWT_SECRET=dev-secret-change-me
```

### 4. Create the database, load schema, seed

```bash
bin/rails db:create db:schema:load db:seed
```

### 5. Start the background worker and the API server

```bash
bundle exec sidekiq -C config/sidekiq.yml &   # background jobs (needs Redis)
bin/rails s                                    # API on http://localhost:3000
```

---

## Running the test suite

```bash
cd i_am_access
rvm use 3.4.5

export DATABASE_HOST=127.0.0.1 DATABASE_PORT=55432
export DATABASE_USERNAME=postgres DATABASE_PASSWORD=postgres
export JWT_SECRET=test-suite-hs256-secret

RAILS_ENV=test bin/rails db:create db:schema:load   # first time only
RAILS_ENV=test bundle exec rspec                     # → 115 examples, 0 failures
```

Run a single file or one example:

```bash
RAILS_ENV=test bundle exec rspec spec/requests/iam/users_spec.rb
RAILS_ENV=test bundle exec rspec spec/requests/iam/auth_spec.rb:20
```

---

## Demo credentials (after `db:seed`)

| Role           | Email                            | Password       | Tenant slug      |
|----------------|----------------------------------|----------------|------------------|
| platform_admin | `ops@netgym.com`                 | `Password123!` | `system`         |
| tenant_admin   | `priya@stmarys-school.in`        | `Password123!` | `stmarys-school` |
| coordinator    | `coordinator@stmarys-school.in`  | `Password123!` | `stmarys-school` |
| teacher        | `asha@stmarys-school.in`         | `Password123!` | `stmarys-school` |

### Smoke test — login

```bash
curl -s -X POST http://localhost:3000/api/v1/auth/login \
  -H 'Content-Type: application/json' \
  -d '{"email":"priya@stmarys-school.in","password":"Password123!","tenant_slug":"stmarys-school"}'
```

Use the returned `access_token` on protected endpoints:

```bash
curl -s http://localhost:3000/api/v1/users -H "Authorization: Bearer <access_token>"
curl -s http://localhost:3000/api/v1/me    -H "Authorization: Bearer <access_token>"
```

---

## Troubleshooting

- **`LoadError: cannot load such file -- csv`** — `csv` is not a default gem on Ruby 3.4;
  it's already in the `Gemfile`. Run `bundle install`.
- **`rvm use 3.4.5` errors / `__rvm_parse_args: command not found`** — your shell didn't
  load RVM's functions. Run inside a clean login shell:
  ```bash
  env -i HOME="$HOME" PATH=/usr/bin:/bin:/usr/local/bin bash -lc \
    'source $HOME/.rvm/scripts/rvm && rvm use 3.4.5 && cd "'"$PWD"'" && <command>'
  ```
- **Postgres auth failures on 5432** — a different local cluster may own that port; use the
  containerized PG on **55432** (Option B) instead.
- **`PendingMigrationError` in tests** — re-run `RAILS_ENV=test bin/rails db:schema:load`.
- **Jobs not processing** — ensure Sidekiq is running and `REDIS_URL` points at a live Redis.

---

## Useful endpoints (all under `/api/v1`, JSON)

| Method | Path | Access |
|--------|------|--------|
| POST | `/auth/login` `/auth/refresh` `/auth/logout` | public |
| POST | `/auth/password_reset` · PUT `/auth/password_reset/:token` | public |
| GET/PATCH | `/me` | authenticated (self) |
| GET/POST/PATCH/DELETE | `/users` (+ `/users.csv`) | admins |
| GET/POST/PATCH | `/roles` · POST/DELETE `/roles/:id/permissions` · GET `/permissions` | platform_admin |
| GET/POST/PATCH | `/tenants` | platform_admin |
| GET | `/audit_logs` (+ `/audit_logs.csv`) | admins |
| GET/PUT | `/notifications` | authenticated |
| GET | `/dashboard/summary` · `/reports/failed_logins` | admins |
