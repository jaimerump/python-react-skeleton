# Backend architecture (`src/app/`)

A FastAPI + `svcs` DI + SQLAlchemy/Alembic (Postgres) backend with a separate
SQS-polling worker. The defining idea is a **three-layer split** — `lib` / `api` /
`worker` — so the API and worker are thin entry points over a shared, framework-agnostic
core, with the boundaries enforced by a machine check. This is a skeleton: `Job` is the
only model, `/health` + `/ready` the only endpoints, and there are no concrete worker
handlers yet — everything else is documented extension points.

## Layer model

```
src/app/
├── lib/      # shared core — imports NEITHER api NOR worker
├── api/      # FastAPI app (imports lib only)
└── worker/   # SQS worker (imports lib only)
```

Boundaries are enforced by import-linter (`pyproject.toml` `[tool.importlinter]`,
run with `uv run lint-imports`): `lib` may import neither `api` nor `worker`; `api` and
`worker` may import `lib` but never each other. This mirrors the frontend's import-boundary
philosophy — see [frontend.md](frontend.md).

Packaged src-layout via hatchling (`packages = ["src/app"]`); Python ≥ 3.12, managed with
`uv` (`uv.lock`).

## `lib/` — the core

- **`config/`** — `Settings` (`settings.py`) composes four domain mixins over
  pydantic-settings `BaseSettings`. Env prefix `APP_`, reads `.env`, accessed **only**
  through `get_settings()` (an `lru_cache` singleton) — never `os.environ`. A
  `model_validator` enforces production-safety rules (e.g. a configured queue requires a
  DLQ in production). Groups: database, sqs/aws, worker, pagination, plus top-level
  `environment` with an `is_production` property.
- **`models/`** — `base.py` has `Base(DeclarativeBase)` + `TimestampMixin`
  (`created_at`/`updated_at`). `job.py` defines the `jobs` table: UUID PK, indexed
  `job_type` and `status` (`JobStatus` StrEnum: NEW/STARTED/COMPLETED/FAILED), JSONB
  `payload`, and a `version` column used for **optimistic locking** → `StaleDataError`
  → HTTP 409. `models/__init__.py` re-exports every model so `Base.metadata` is complete
  for Alembic autogenerate and test schema creation.
- **`schemas/`** — framework-agnostic Pydantic views of rows (e.g. `JobRecord`).
- **`services/`** —
  - `database.py`: `DatabaseService` owns the `Engine` (pool pre-ping, sized pool,
    per-statement timeout) and a `sessionmaker` (`expire_on_commit=False`).
    `session_scope()` is a transactional context manager (commit/rollback/close);
    `BaseService` removes session boilerplate for subclasses; `wait_for_database_schema()`
    polls for connectivity + the `alembic_version` table before services register.
  - `job_service.py`: `JobService` implements the NEW → STARTED → COMPLETED/FAILED state
    machine, locking rows with `SELECT ... FOR UPDATE` to prevent double-processing
    (`create_job`, `has_active_job` dedup guard, `mark_started/completed/failed`).
- **`sqs/client.py`** — `SQSClient`, a thin boto3 wrapper (shared singleton: the API
  enqueues, the worker consumes). Note: `send_message` returns `None` (no exception)
  when no queue is configured — a 200 API response is **not** proof the job was queued.
- **`service_registry.py`** — central svcs registration (see below).
- **`jobs.py`** — the enqueue choke point: `queue_url_for_job_type()` is the single path
  every enqueue must use, so splitting the worker by job category later is config, not
  call-site edits.

## Dependency injection (`svcs`)

`lib/service_registry.py` registers against **core `svcs` (never `svcs.fastapi`)** so the
API and worker reuse the exact same registration via `register_all_services(registry)`:

- Singletons via `register_value` — `DatabaseService` (with a close hook), `SQSClient`.
- Per-container factory via `register_factory` — `JobService` (its `create_job_service`
  pulls `DatabaseService` out of the container).

A service, by convention, is a class extending `BaseService` + a `create_*` factory + one
registration line; group registrations into `register_<domain>_services` functions.

- **API** resolves within endpoints: `services: svcs.fastapi.DepContainer`, then
  `await services.aget(DatabaseService)`.
- **Worker** builds its own `svcs.Registry()`, calls `register_all_services`, and
  resolves via `await container.aget(...)`; handlers get services through
  `WorkerServices.create()`.

## API layer (`api/`)

- **`main.py`** — `create_app()` builds the `FastAPI` app, mounts routers, registers
  exception handlers, and adds middleware; module-level `app = create_app()` is the ASGI
  target (`uvicorn app.api.main:app`). The `@svcs.fastapi.lifespan` runs
  `wait_for_database_schema` (blocking until the DB is reachable and migrated), then
  registers services. Exception handlers map `StaleDataError` → 409 and otherwise
  unexpected `Exception` → 500 (`internal_error`), while letting `HTTPException` through.
- **`router_registry.py`** — `mount_all_routers(app)` is the single include point;
  a commented template line shows the `app.include_router(<domain>.router,
  prefix="/<domain>")` convention (register static paths before dynamic ones).
- **Middleware** (`middleware/`), outermost first: CORS → correlation-id (`X-Request-ID`
  via a `ContextVar`) → CSRF (double-submit cookie on unsafe methods) → security headers.
  `auth.py` provides a `Principal` + `require_principal` dependency that is a **deliberate
  fail-closed stub** (always 401 until real auth is wired) — authorization is a separate
  `Depends`, never folded into the svcs container.
- **Error conventions** (`schemas/base.py`): `InputSchema` (extra forbidden),
  `ResponseSchema` (from-attributes), an `ErrorCode` StrEnum, and `typed_http_exception()`
  which serializes `{"detail": {"message", "error_code"}}` for the frontend to branch on.
- **Endpoints today** (`routers/health.py`): `GET /health` (liveness, no dependencies)
  and `GET /ready` (resolves `DatabaseService`, 503 if the DB is unreachable).

## Worker (`worker/`)

Entry: `python -m app.worker` (or the `worker` console script) → `run_worker()`, which
builds its own registry, resolves `SQSClient`, constructs `Worker`, installs
SIGTERM/SIGINT shutdown handlers, runs the loop, then closes the registry. Requires
`APP_SQS_QUEUE_URL`.

`Worker` long-polls SQS and processes each batch concurrently under an
`asyncio.Semaphore`; since boto3 is synchronous, SQS calls run via `run_in_executor`.
Message lifecycle branches on exception type (`worker/exceptions.py`):

- success → delete the message;
- `NonRetryableJobError` (bad payload / business rule) → send to DLQ + delete;
- `RetryableJobError` (transient) → leave it; the visibility timeout redelivers;
- any **other** exception → treated as retryable (a bug can therefore loop forever).

Dispatch (`job_router.py`): `parse_message_body` (JSON object or non-retryable) →
`route()` validates a string `job_type`, checks `_REQUIRED_FIELDS` per type (poison
messages fail early), guards `_depth` against runaway chains, then calls
`get_handler(job_type).handle(data)`. The handler registry (`handlers/base.py`) maps
job types to `JobHandler` subclasses via the `@register_handler` decorator, which **only
runs on import** — so every handler module must be imported in `handlers/__init__.py` or
its messages go straight to the DLQ.

Adding a handler is a process with several silent failure modes; follow the checklist in
[docs/processes/adding-an-automated-job.md](../processes/adding-an-automated-job.md).

## Migrations

Alembic lives in `migrations/` (`alembic.ini` sets `script_location` and prepends `src`
to the path). `env.py` imports `Base` for complete metadata, sets the URL from
`get_settings().database_url`, and connects with retry/backoff. One migration exists:
`0001_initial_schema_jobs.py` (the `jobs` table, its indexes, and the `job_status` enum).
Revision IDs are zero-padded incrementing numbers (`0001`, `0002`, …) rather than Alembic's
default hashes. Create a migration with `scripts/new_migration.sh "<message>"`, which reads
the highest existing number and increments it — no database needed (pass `--autogenerate`
through only when you want Alembic to diff a live schema). The merge-time collision rule
still applies — see [docs/processes/github-hygiene.md](../processes/github-hygiene.md).

## Testing and dev

Tests mirror the layers (`tests/api`, `tests/lib`, `tests/worker`, `tests/integration`),
`asyncio_mode = auto`, `pythonpath = ["src"]`. Fixtures (`tests/conftest.py`) spin up a
session-scoped testcontainers Postgres and build the schema from `Base.metadata`
(Alembic round-trip is tested separately); an autouse fixture resets rows between tests.
`tests/worker/conftest.py` snapshots/restores the handler registry for isolation.

Dev commands — the whole stack runs under Tilt (`scripts/generate-env.sh` then `tilt up`);
see the [README](../../README.md#getting-started) and
[ADR 0001](../decisions/0001-tilt-local-development-environment.md). Under Tilt the API,
worker, and migrations run as Docker Compose services built from the repo's `Dockerfile`
(same entry points — `uvicorn app.api.main:app`, `python -m app.worker`,
`alembic upgrade head`), ordered `postgres → migrations → api → ui` (worker + LocalStack via
the `docker-compose.localstack.yml` overlay). The equivalent manual sequence:

```bash
uv sync                                    # install deps
cp .env.example .env                       # configure
docker compose up -d                       # Postgres + LocalStack (SQS)
uv run alembic upgrade head                # create the schema
uv run uvicorn app.api.main:app --reload   # API at http://localhost:8000
uv run python -m app.worker                # worker (needs APP_SQS_QUEUE_URL)
```

Checks: `uv run pytest`, `uv run ruff check .`, `uv run mypy src`, `uv run lint-imports`.
