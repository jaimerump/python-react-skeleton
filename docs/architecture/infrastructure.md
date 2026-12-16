# Infrastructure architecture (`infra/`)

> **Status: not stood up.** The Terraform in [`infra/`](../../infra/) describes the target
> AWS environments but **has not been applied to dev or prod** — nothing exists in any AWS
> account yet. A resource "in the code" doesn't exist until it's applied. See
> [ADR 0002](../decisions/0002-terraform-aws-infrastructure.md) for the decision and
> tradeoffs.

AWS infrastructure as Terraform: **one root config + ~15 small modules**, deployed **per
environment** (dev + prod) via a partial S3 backend, with a GitHub OIDC least-privilege
deploy role so CI needs almost no secrets. The runtime it provisions mirrors the app
([backend.md](backend.md)): the one backend image runs the API, the worker, and migrations
by varying the container command, behind an ALB, with Postgres, SQS, and a static S3 +
CloudFront frontend.

## Load-bearing patterns

- **Deterministic naming** — every resource name is `project-env-role`, computed from a
  `name_prefix` local, so CI can hardcode ids instead of syncing them as secrets.
- **One switch hardens prod** — `is_production = environment == "prod"` drives multi-AZ,
  per-AZ NAT, deletion protection, backup retention, VPC flow logs, and alarms. Few knobs,
  little drift.
- **Modules emit IAM policies** — each module returns its resources **plus a scoped IAM
  policy ARN**; the root aggregates those onto the ECS task role
  (`additional_task_policy_arns`). Least privilege composes automatically.
- **Optional pieces are `count`-gated** — `enable_waf`, `enable_cloudfront`, `enable_worker`,
  `enable_worker_autoscaling`, `enable_github_oidc`, `enable_alarm_sns_topic`. One tfvars
  line toggles a capability; consumers guard the same flag.
- **Thin CI boundary** — only `github_actions_role_arn`, `api_url`, and
  `cloudfront_distribution_id` need to become GitHub secrets; everything else is derived by
  naming convention.

Tags `{Project, Environment, ManagedBy=terraform}` flow into every module and are
load-bearing: the CI deploy role's IAM conditions key on `Project`/`Environment`.

## Module map

| Module | Purpose |
|---|---|
| `vpc` | subnets, NAT (per-AZ in prod, one in dev), route tables, the three chained SGs, prod flow logs |
| `alb` | public ALB, :80→:443 (or HTTP-only until an ACM cert is set), `ip` target group, `/health` check |
| `cloudfront` | OAC frontend origin + `/api/*`→ALB (edge function strips `/api`) + `/static`,`/public`→media |
| `waf` | WAFv2 REGIONAL web ACL on the ALB |
| `ecs` | Fargate cluster + API service (circuit breaker, `ignore_changes=[desired_count]`) + two IAM roles + CPU/mem autoscaling |
| `ecs-worker` | thin SQS-consumer service reusing the cluster + roles; SQS-backlog metric-math autoscaling |
| `ecr` | one backend repo, scan-on-push, lifecycle |
| `eventbridge` | scheduler role for cron jobs that enqueue SQS (the worker dispatches on `job_type`) |
| `rds` | Postgres 16, private, encrypted; HA from `is_production` |
| `s3` | private frontend + media buckets (OAC read), runtime per-tenant IAM |
| `sqs` | `-jobs` queue + `-jobs-dlq` (redrive) |
| `kms` | one narrow CMK (inert until the app adds token encryption) |
| `secrets` | one consolidated secret; `database_url` is TF-managed, other keys blank + `ignore_changes` |
| `cloudwatch` | the shared ECS log group; prod alarms + dashboard + SNS |
| `github-oidc` | OIDC provider (once) + per-env repo-scoped deploy role |

## Network & security tiering

Tiering is enforced by **security-group reference chaining**, not extra subnet tiers — each
inner tier accepts its port only from the previous tier's SG:

```
Internet → CloudFront → ALB [alb-sg: 80/443 from 0.0.0.0/0]  (public subnets, WAF here)
                         → ECS [ecs-sg: 8000 only from alb-sg] (private subnets, no public IP)
                             → RDS [rds-sg: 5432 only from ecs-sg] (private subnets)
```

The only internet-facing SG is the ALB's; Fargate tasks and RDS are private. Edge access to
S3 is CloudFront OAC only (buckets stay fully private, SSE-S3 so OAC reads without KMS
grants). The worker shares `ecs-sg` with no inbound listener.

**`/api` routing:** the SPA calls `/api/*`, but the backend serves routes at root
(`/health`, `/ready`, …) — the dev Vite proxy strips `/api`. In AWS, a CloudFront
viewer-request **function strips the `/api` prefix** before the request reaches the ALB,
preserving that behavior.

## Per-environment model

One root config; behavior varies entirely through `environments/<env>/terraform.tfvars` +
`backend.hcl` (the state key is the only per-env backend axis). dev is cost-tuned (2 AZs,
one NAT, `db.t3.small`, WAF/SNS off); prod is HA (3 AZs, per-AZ NAT, `db.r6g.large`,
multi-AZ, WAF/SNS on). Most HA differences derive from `is_production`, not separate
variables. **dev is applied first** (it creates the account-wide OIDC provider); later envs
set `create_github_oidc_provider = false`.

### Adding an environment (e.g. staging)

Deliberately cheap — no new modules, no root edits:

1. **State key:** add `environments/staging/backend.hcl` with a new `key`
   (`staging/terraform.tfstate`); keep the same `bucket`, `region`, and `dynamodb_table`.
2. **Config:** add `environments/staging/terraform.tfvars` with `environment = "staging"`
   and sizing/flags between dev and prod. ⚠ Also add `"staging"` to the `environment`
   variable's `validation` in `infra/variables.tf` (it currently allows only `dev`/`prod`),
   or the plan fails.
3. **OIDC:** set `create_github_oidc_provider = false` (the provider already exists from
   dev) — a new per-env deploy role is still created.
4. **Bootstrap + apply:** `scripts/init.sh staging` → `plan.sh staging` → `apply.sh staging`,
   then `terraform output github_actions_role_arn` for the env's GitHub secret.
5. ⚠ **Set every `enable_*` flag explicitly** in the new tfvars — an omitted flag silently
   falls to its variable default, which may not be what you want for that tier.

When CI exists, this is also where you'd add the env's `AWS_<ENV>_DEPLOY_ROLE_ARN` /
`<ENV>_API_URL` secrets and a `deploy-<env>` workflow (copy dev's, swap the env name + role
secret). No such workflows exist yet.

## Bootstrapping & the CI hand-off

Two chicken-and-egg problems shape the order: state can't be remote until the state bucket
exists, and CI can't deploy until the OIDC role exists. So the **first apply per account is
operator-run** with admin creds:

```
scripts/init.sh <env>   # bootstrap state bucket (versioning+SSE+BPA) + lock table, then init
scripts/plan.sh <env>
scripts/apply.sh <env>  # prod requires typing a confirmation phrase
terraform output github_actions_role_arn   # paste into the env's GitHub secret
```

From then on CI self-serves applies via OIDC. The infra→CI secret sync is **manual**
(copy-paste) — a known discipline risk (ADR 0002).

> **Deviation from the blueprint:** it pins `module.kms depends_on module.github_oidc`; we
> omit that pin because our task role aggregates the KMS policy and the OIDC role
> `PassRole`s that task role by deterministic *name*, which would make the dependency
> circular. The CI role gets KMS access via its Terraform-apply permissions instead.

## Validate without applying

```bash
cd infra
terraform init -backend=false
terraform validate
terraform fmt -recursive -check
```
