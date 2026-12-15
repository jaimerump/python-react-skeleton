# infra/ — Terraform (AWS)

> **Status: not stood up.** This Terraform describes the target AWS environments
> (dev + prod) but **has not been applied to any account yet** — a resource in the
> code doesn't exist until it's applied to an environment. See
> [ADR 0002](../docs/decisions/0002-terraform-aws-infrastructure.md) and
> [docs/architecture/infrastructure.md](../docs/architecture/infrastructure.md).

One root config + ~15 small modules, deployed **per environment** via a partial S3
backend, with a GitHub OIDC least-privilege deploy role so CI needs almost no secrets.

## Layout

- `main.tf` / `variables.tf` / `locals.tf` / `outputs.tf` — root wiring + the knobs.
- `backend.tf` — partial S3 backend (values supplied at init from `backend.hcl`).
- `environments/<env>/` — `backend.hcl` (state key) + `terraform.tfvars` (sizing/flags).
- `modules/` — `vpc`, `alb`, `cloudfront`, `waf`, `ecs`, `ecs-worker`, `ecr`,
  `eventbridge`, `rds`, `s3`, `sqs`, `kms`, `secrets`, `cloudwatch`, `github-oidc`.
- `scripts/` — `init.sh` (bootstrap state bucket + lock table, then init),
  `plan.sh`, `apply.sh`, `destroy.sh` (prod needs a typed confirmation phrase).

## First apply (per account, by an operator with admin creds)

```bash
scripts/init.sh dev      # creates the state bucket + lock table, then terraform init
scripts/plan.sh dev
scripts/apply.sh dev
terraform output github_actions_role_arn   # paste into GitHub secrets
```

Then `dev` env is applied first (it creates the account-wide OIDC provider); every
later env sets `create_github_oidc_provider = false`.

## Validate without applying

```bash
terraform init -backend=false
terraform validate
terraform fmt -recursive -check
```

## Project name

Resources use `project = "app"` (the skeleton's placeholder). Renaming the skeleton
(`docs/processes/customizing-the-skeleton.md`) also covers this tree.
