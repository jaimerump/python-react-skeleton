# Creating a new service

A **service** here means a separate **deployable process** — its own running container with
its own lifecycle — not the `BaseService` DI class that
[README's "Adding a service"](../../README.md#adding-a-service) and
[backend.md](../architecture/backend.md) describe. This is the big-lift version: a new
service spans code, Docker, Tilt, CI, Terraform, and docs, and **each layer is a separate
place to forget.**

Reach for a new service when you need **isolation a router or a background job can't give**.
Two common examples — **not** the whole list: **blast radius** (scope a service to only the
data it needs, so a bug or breach can't leak the rest) and **scaling** (a workload that
scales on a different axis than the rest). If you only need an endpoint, add a router via
`src/app/api/router_registry.py`; if you only need background work, follow
[adding-an-automated-job.md](./adding-an-automated-job.md). Neither is a new service.

## Pick a template

Don't start from scratch — clone the closest existing thing and strip it down:

- **New frontend** → template off `ui/` (React + Vite feature-slice SPA).
- **New synchronous backend** → template off the API, `src/app/api/` (FastAPI app factory,
  router registry, middleware).
- **New async backend** → template off the worker, `src/app/worker/` (SQS loop, handler
  registry, retry semantics).

## Encapsulation

A new service obeys the **same boundaries as the existing ones**. A new backend service
imports `app.lib` only — it **never reaches into `app.api` or `app.worker`** (nor they into
it). Services talk through `lib` alone: shared DB rows and SQS messages, never each other's
modules.

- **Add the boundary to the machine check**, or it's a convention nobody enforces: a new
  Python package gets its own contracts in `pyproject.toml` `[tool.importlinter]` (run with
  `uv run lint-imports`); a new frontend mirrors the `no-restricted-imports` rules in
  `ui/eslint.config.js`.
- ⚠ For a **blast-radius** service, the isolation *is the point*: give it its own DB
  credentials and queue scoped to only the data it needs. A service that can read everything
  hasn't shrunk any blast radius.

## Shared steps

1. **Write an ADR first.** A new service is explicitly a "significant" decision — see
   [architecture-decision-records.md](./architecture-decision-records.md); scaffold it with
   `scripts/new_adr.sh "<title>"`. Record *why* this is its own service (the isolation it
   buys) and exactly what data it may touch.
2. **Scaffold from the template** (above), obeying encapsulation. Register its DI through the
   shared `src/app/lib/service_registry.py` (core `svcs`, not a private registry), and add
   the import-linter / ESLint boundary entry so the new package can't drift.
3. **Docker.** Add a compose service block: reuse `image: ${API_IMAGE:-app_api}` with a new
   `command` if it's another role of the same backend package (how `worker` is layered on),
   else a new `Dockerfile` / build target. Core always-on services go in
   `docker-compose.yml`; AWS-dependent ones go in the `docker-compose.localstack.yml` overlay.
4. **Tilt + ports.** Add a `<NAME>_PORT_BASE` constant to `scripts/_ports.sh` and wire it into
   the `compute_ports` body and the `export` line; add it to the scan/kill loops in
   `tilt-auto.sh` and `tilt-cleanup.sh`; and add a `dc_resource('<service>', resource_deps=[...])`
   to the `Tiltfile` (Tilt ignores compose `depends_on`). ⚠ **Mirror the same base port in the
   `Tiltfile` ports dict** — the math is duplicated in bash and Starlark with nothing shared, so
   an edit in one place and not the other drifts silently.
5. **CI.** Run the gates the service's language needs — backend: `uv run pytest` / `ruff check` /
   `mypy src` / `lint-imports`; frontend: `npm run lint` / `typecheck` / `test` / `build`.
   ⚠ There is **no CI workflow in the skeleton yet** — the first service that needs one
   establishes it (e.g. under `.github/workflows/`); call that out in the ADR.
6. **Terraform.** Add the cloud resources the service needs in [`infra/`](../../infra/)
   (see [infrastructure.md](../architecture/infrastructure.md) for the module map and the
   stand-up-a-new-service recipe): a compute/runtime target (reuse the ECS cluster + the two
   task roles; attach app permissions via module-emitted policy ARNs on
   `additional_task_policy_arns`, don't write new inline blocks), its scoped `APP_`-prefixed
   secrets/env, and — for an async service — its **own SQS queue + DLQ** (`src/app/lib/jobs.py`
   already routes job types to per-category queues, so splitting is config, not call-site
   edits). ⚠ The infra is **in the repo but not stood up** — a resource "in the code" doesn't
   exist until it's `terraform apply`-ed to each environment.
7. **Docs.** Describe the new service and its boundary in
   [backend.md](../architecture/backend.md) (or [frontend.md](../architecture/frontend.md)),
   and keep [AGENTS.md](../../AGENTS.md) current.

## Tests (ship with the code)

- Mirror the template's test layout: a backend service adds a `tests/<layer>/` suite beside
  `tests/api`, `tests/lib`, `tests/worker`; a frontend adds its Vitest unit tests and a
  Playwright flow.
- Add a boundary test for the isolation you claimed: assert the service can reach only the
  data it's scoped to. ⚠ The blast-radius guarantee is worthless if nothing proves it holds.
