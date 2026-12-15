# ADR: Tilt local development environment

**Status**: Accepted
**Date**: 2026-12-07
**Author**: Jaime Rump

## Context
The stack is multi-service: a FastAPI API, an SQS-polling worker, Postgres, and a
React/Vite UI, with LocalStack mocking SQS. Standing it up locally meant a six-step manual
sequence (`uv sync` → `cp .env.example .env` → `docker compose up -d` → `alembic upgrade
head` → `uvicorn …` → `python -m app.worker`), spread across the backend's own shell and a
separate `npm run dev` for the UI, with the SQS queue created by hand. That is slow to start,
easy to get wrong (the worker refuses to boot without its queue; the API blocks until
migrations have run), and impossible to run twice side by side — a real need now that
branches and agents are worked on in parallel.

The requirement that sparked this: make the whole stack start with one command, hot-reload on
both backend and frontend, and run as several isolated instances at once. A follow-on need
was testing OAuth-style redirect flows against real providers, which requires a stable public
URL pointing at the local UI.

## Decision
Adopt **Tilt orchestrating Docker Compose** as the local-dev environment, following the
portable blueprint in the attachment. Concretely:

| Piece | Choice |
|---|---|
| Orchestrator | `Tiltfile` — live-update image builds, re-declared boot order, per-instance ports |
| Services | `docker-compose.yml` base (`postgres → migrations → api → ui`) |
| AWS mock | `docker-compose.localstack.yml` overlay (localstack SQS + init container + worker), on by default, opt out with `--no-localstack` |
| Images | `Dockerfile` (2-stage uv → slim, non-root; runs api/worker/migrations) and `ui/Dockerfile` (deps/dev/build/production-nginx) |
| Multi-instance | one port formula (`scripts/_ports.sh`, mirrored in the Tiltfile); `COMPOSE_PROJECT_NAME=app-<instance>` + per-instance image names |
| Scripts | `generate-env.sh`, `tilt-auto.sh`, `tilt-cleanup.sh`, `tilt-cleanup-all.sh`, `tilt-ngrok.sh` |

Scope is the **core dev loop only**. The blueprint's test/headed/noVNC/load-test overlays and
a seeding service were deliberately omitted — this repo has no auth middleware to disable, no
seed script, and no S3/KMS, so those overlays would be empty scaffolds today. They can be
added later as thin overlay files.

## Alternatives considered
- **Keep the manual command sequence** — zero new tooling, but no one-command start, no hot
  reload for the containerized path, no parallel instances, and the error-prone ordering
  stays. Rejected: it does not meet the requirement.
- **Plain Docker Compose (no Tilt)** — `depends_on` conditions already order a `compose up`,
  but Compose gives no live-update dev loop, no per-instance port templating, and a clumsy UI
  for logs/status. Rejected as the primary interface; the Compose files are still the
  substrate Tilt drives.
- **Dev Containers / VS Code devcontainers** — editor-centric and single-instance; doesn't
  solve running N isolated stacks and ties the workflow to one editor. Deferred.

## Consequences
### Positive
- `tilt up` (or `scripts/tilt-auto.sh`) brings up the whole stack in the right order with hot
  reload on `src/` and `ui/src/`.
- Multiple isolated instances run in parallel via one port formula; cleanup scripts tear them
  down safely (docker-first, allowlist-filtered kills).
- No real AWS needed — SQS runs in LocalStack and the init container creates the queues the
  worker requires.
- `scripts/tilt-ngrok.sh` exposes the UI over a stable ngrok domain for OAuth redirect testing.

### Negative / limitations
- New host prerequisites: Docker, Tilt, and (for the tunnel) ngrok.
- The port formula lives in two languages (bash `_ports.sh` and Starlark in the `Tiltfile`);
  the base ports must be kept in sync by hand.
- `.env` is generated manually (not on every `tilt up`) to avoid clobbering a hand-edited file
  — a deliberate footgun-avoidance, but a step a newcomer can forget (the launch scripts run it
  if `.env` is missing).
- `node_modules`/`.venv` live in volumes shadowing the bind mount; a dependency change needs an
  image rebuild and, for the UI, `scripts/tilt-cleanup.sh -v` to drop the stale volume.

## Revisit when
- The API is split into multiple domain services (the blueprint's §3 extension point applies).
- The app starts using S3, KMS/encryption, or real auth — then add the corresponding overlay
  (and reconsider the omitted test overlay).
- We want CI to run the stack (there is no `tilt ci` wiring today).

## Implementation
`Tiltfile`, `docker-compose.yml`, `docker-compose.localstack.yml`, `Dockerfile`,
`ui/Dockerfile`, and `scripts/{_ports,generate-env,tilt-auto,tilt-cleanup,tilt-cleanup-all,tilt-ngrok}.sh`.
Boot order is re-declared with `resource_deps` in the Tiltfile because Tilt ignores Compose
`depends_on` conditions.

## Sources
- The "Local Dev Environment — Build Instructions" blueprint (distilled from Lunchtable).
