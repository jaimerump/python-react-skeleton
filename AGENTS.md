# AGENTS.md

This repo keeps its knowledge in `docs/`. Before working in an area, read the relevant
doc; when your change makes one out of date, update it.

## Where the knowledge lives

| Directory | What it holds | Consult it when… |
|---|---|---|
| [`docs/architecture/`](docs/architecture/) | **How the system works** — [`frontend.md`](docs/architecture/frontend.md) (the `ui/` app), [`backend.md`](docs/architecture/backend.md) (the `src/app/` FastAPI + worker), [`infrastructure.md`](docs/architecture/infrastructure.md) (the AWS `infra/` Terraform, **not stood up yet**). | …you're changing code and need to know how a piece fits together. Keep these current when the architecture changes. |
| [`docs/decisions/`](docs/decisions/) | **Why we did what we did** — Architecture Decision Records (one per significant decision). | …you need the reasoning behind a design, or you're making a significant decision (then write an ADR). |
| [`docs/processes/`](docs/processes/) | **How we do things** — repeatable procedures (see list below). | …you're about to do a task one of them covers. Follow it. |
| [`docs/postmortems/`](docs/postmortems/) | **Where things went wrong** — a blameless record per incident. | …something broke (then write one), or before working in a fragile area (read past ones to avoid repeating a failure). |

### Processes

- [`customizing-the-skeleton.md`](docs/processes/customizing-the-skeleton.md) — rename the generic `app` name to your real project name (run once when adopting the skeleton).
- [`adding-an-automated-job.md`](docs/processes/adding-an-automated-job.md) — the checklist for adding a worker job (the failure modes are silent).
- [`creating-a-new-service.md`](docs/processes/creating-a-new-service.md) — when and how to stand up a new deployable service (frontend / sync API / async worker), across code, Docker, Tilt, CI, and Terraform.
- [`github-hygiene.md`](docs/processes/github-hygiene.md) — turning a customer requirement into epics/issues, the work order, and PR conventions.
- [`postmortems.md`](docs/processes/postmortems.md) — the postmortem process and the guardrail ladder.
- [`architecture-decision-records.md`](docs/processes/architecture-decision-records.md) — when and how to write an ADR.
- [`customer-facing-documentation.md`](docs/processes/customer-facing-documentation.md) — rules for docs we show customers (self-contained, no internals, focused on money/data/compliance guarantees).

## Scaffolding scripts

Numbered artifacts are created with scripts in [`scripts/`](scripts/), which pick the next
`NNNN` off the highest existing file (no database needed):

- `scripts/new_adr.sh "<title>"` → `docs/decisions/NNNN-<slug>.md`
- `scripts/new_postmortem.sh "<title>"` → `docs/postmortems/NNNN-<slug>.md`
- `scripts/new_migration.sh "<message>"` → `migrations/versions/NNNN_<slug>.py`

## Local development

The full stack runs under Tilt + Docker Compose (`scripts/generate-env.sh`, then `tilt up`
or `scripts/tilt-auto.sh`). See the [README](README.md#getting-started) and
[ADR 0001](docs/decisions/0001-tilt-local-development-environment.md). The port math lives in
`scripts/_ports.sh` and is mirrored in the `Tiltfile` — keep the base ports in sync.

## Infrastructure

AWS infrastructure-as-code lives in [`infra/`](infra/) (Terraform, two-env dev + prod) with
its own [`README`](infra/README.md), bootstrap scripts (`infra/scripts/`), and
[architecture doc](docs/architecture/infrastructure.md) /
[ADR 0002](docs/decisions/0002-terraform-aws-infrastructure.md). ⚠ It is **in the repo but
not stood up** — nothing has been applied to any AWS account, and a resource in the code
doesn't exist until it's applied to each environment.
