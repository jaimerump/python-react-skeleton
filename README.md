# app

> This is a generic version of the core framework that I built for LunchTable and MeasureIQ. This structure has been tested in production, performs well, and significantly improved my productivity.

Backend built on **FastAPI + `svcs` DI + SQLAlchemy/Alembic on Postgres + a separate
SQS-polling worker**, organized as three layers so the API and worker are thin entry
points over a shared, framework-agnostic core.

## Layout

```
src/app/
├── lib/      # shared core — imports NEITHER api NOR worker
├── api/      # FastAPI app (imports lib only)
└── worker/   # SQS worker (imports lib only)
```

The `api → lib`, `worker → lib`, `lib → neither` boundary is enforced by import-linter
(`uv run lint-imports`). Keep it green.

## Documentation

- [docs/architecture/backend.md](docs/architecture/backend.md) — backend (`src/app/`) architecture.
- [docs/architecture/frontend.md](docs/architecture/frontend.md) — frontend (`ui/`) architecture.
- [docs/architecture/infrastructure.md](docs/architecture/infrastructure.md) — AWS infrastructure (`infra/`), **not stood up yet**.
- [docs/processes/customizing-the-skeleton.md](docs/processes/customizing-the-skeleton.md) — using this skeleton for a real app: rename `app` → your project name (`scripts/rename-project.sh`).

## Getting started

The whole stack (Postgres → migrations → API → UI, plus LocalStack + the worker) runs
with one command via [Tilt](https://tilt.dev). Needs Docker + Tilt installed.

```bash
scripts/generate-env.sh    # create .env (copies ~/.app/.env if present, else .env.example)
tilt up                    # build + run everything with hot reload; UI at http://localhost:10350
```

- API `http://localhost:8000`, UI `http://localhost:5173`, Tilt dashboard `http://localhost:10350`.
- `scripts/tilt-auto.sh` picks the first free instance so you can run several stacks at once
  (or `INSTANCE=2 tilt up`). `scripts/tilt-cleanup.sh [-v] [instance]` tears one down.
- `scripts/tilt-ngrok.sh` additionally exposes the UI over an ngrok tunnel (set `NGROK_DOMAIN`)
  for testing OAuth redirect flows. `tilt up -- --no-localstack` runs just db+api+ui.

See [ADR 0001](docs/decisions/0001-tilt-local-development-environment.md) for the rationale.

<details>
<summary>Manual (no Tilt)</summary>

```bash
uv sync                                    # install deps into .venv
cp .env.example .env                       # configure (defaults target local docker)
docker compose up -d                       # Postgres + LocalStack (SQS)
uv run alembic upgrade head                # create the schema
uv run uvicorn app.api.main:app --reload   # API at http://localhost:8000
uv run python -m app.worker                # worker (needs APP_SQS_QUEUE_URL)
```
</details>

Health checks: `GET /health` (liveness), `GET /ready` (DB reachable).

## Infrastructure

AWS infrastructure-as-code lives in [`infra/`](infra/) — Terraform for a two-environment
(dev + prod) ECS/Fargate stack (API + worker, RDS, SQS, S3 + CloudFront, GitHub OIDC
deploy role). It is **in the repo but has not been stood up**: nothing has been applied to
any AWS account yet. See [docs/architecture/infrastructure.md](docs/architecture/infrastructure.md)
and [ADR 0002](docs/decisions/0002-terraform-aws-infrastructure.md). It validates without
AWS: `cd infra && terraform init -backend=false && terraform validate`.

## Development

```bash
uv run pytest            # tests (spins up Postgres via testcontainers)
uv run ruff check .      # lint
uv run mypy src          # type check
uv run lint-imports      # architecture boundary check
```

## Adding a service

A service is a class extending `BaseService` + a `create_*` factory + one registration
line in `lib/service_registry.py`. Endpoints resolve it with
`await services.aget(MyService)`. Keep authorization a separate `Depends`.

## Creating a new deployable service

A separate running process (a new frontend, API, or worker) is a bigger step — see
[docs/processes/creating-a-new-service.md](docs/processes/creating-a-new-service.md).

## Adding an async job

See [docs/processes/adding-an-automated-job.md](docs/processes/adding-an-automated-job.md).
The failure modes are all silent, so follow the checklist and verify the side effect.
