# ADR: Terraform AWS infrastructure

**Status**: Accepted
**Date**: 2026-12-15
**Author**: Jaime Rump

## Context
The skeleton has a production-tested runtime shape — a FastAPI API, an SQS-polling
worker, Postgres, and a static React/Vite UI — and a one-command local environment
(Tilt/Compose, [ADR 0001](0001-tilt-local-development-environment.md)). But it had **no
infrastructure-as-code**: [`creating-a-new-service.md`](../processes/creating-a-new-service.md)
step 6 said "there is no IaC in the skeleton yet — establish it with the first deployed
service," and ADR 0001's "Revisit when" anticipated S3/KMS/real-AWS.

The requirement that sparked this: give the first deployable a home in AWS — a repeatable,
reviewable way to stand up the API + worker + their datastores, for a **two-environment
model (dev for testing, prod for live)**, without hand-clicking the console or syncing a
sprawl of secrets into CI. We adopt the portable Terraform blueprint distilled from
Lunchtable's `infra/`.

> **This infrastructure is NOT stood up.** The code lives in [`infra/`](../../infra/) and
> is `terraform validate`-clean, but it has **not been applied to any AWS account**.
> Per the blueprint's own rule: a resource in the code doesn't exist until it's applied to
> each environment. Standing it up is a deliberate, operator-run follow-up.

## Decision
Adopt **Terraform on AWS**: one root config + ~15 small modules, deployed **per
environment** through a partial S3 backend, with a GitHub OIDC deploy role. Five patterns
do the work:

| Pattern | What it buys |
|---|---|
| **Deterministic naming** `project-env-role` from a `name_prefix` local | CI hardcodes resource ids instead of syncing them as secrets |
| **One switch hardens prod** `is_production = environment == "prod"` | Multi-AZ, per-AZ NAT, deletion protection, retention, flow logs, alarms all hang off one ternary — not scattered flags |
| **Every module is an IAM-policy emitter** | Each returns resources + a scoped policy ARN; the root aggregates them onto the ECS task role, so least privilege composes automatically |
| **Optional pieces are `count`-gated** (`enable_waf`, `enable_cloudfront`, `enable_worker`, …) | Turning a capability on/off is one tfvars line |
| **Thin CI boundary** | Only a handful of outputs (deploy role ARN, api_url, CloudFront id) become GitHub secrets; everything else is convention-derived |

Concretely: `vpc` (SG-reference tiering alb→ecs→rds, env-driven NAT), `alb`, `cloudfront`
(OAC frontend + `/api/*`→ALB with an edge function that strips the `/api` prefix), `waf`,
`ecs` (Fargate cluster, API service with circuit-breaker + `ignore_changes=[desired_count]`,
two IAM roles, CPU/mem autoscaling), `ecs-worker` (reuses the cluster + roles, SQS-backlog
metric-math autoscaling), `ecr`, `eventbridge`, `rds` (private, encrypted), `s3` (private +
OAC + runtime per-tenant IAM), `sqs` (queue + DLQ), narrow `kms`, one consolidated `secrets`
(hybrid population with `ignore_changes`), `cloudwatch`, and `github-oidc` (provider once +
per-env repo-scoped role). Dev + prod differ only through `environments/<env>/terraform.tfvars`.

**Scope is Terraform only.** The `github-oidc` module creates the CI deploy role, but **no
GitHub Actions workflows** are added — CI is still absent from the skeleton (ADR 0001's "no
`tilt ci`" note stands), and the first deployed service establishes it. The KMS CMK is
provisioned per the blueprint but is **inert today** — no token-encryption code exists yet.

**One deliberate deviation from the blueprint:** the blueprint pins `module.kms depends_on
module.github_oidc` so a CI-driven apply has KMS perms first. We omit it: our task role
aggregates the KMS policy and the OIDC role `PassRole`s that task role by *deterministic
name* (not a module reference), so a hard dependency would be circular. The CI role gets
KMS access through its Terraform-apply permissions instead.

## Alternatives considered
- **AWS CDK / Pulumi** — real-language IaC. Rejected: the blueprint, the team's prior
  production experience, and the "modules emit IAM policies" pattern are all Terraform; no
  reason to diverge.
- **A PaaS (App Runner / Copilot / Elastic Beanstalk)** — less to write. Rejected: hides the
  network tiering, per-env HA, and least-privilege IAM that are the point here, and fights
  the worker + private-RDS topology.
- **Console click-ops** — fastest to a first environment. Rejected: not reviewable, not
  repeatable across dev/prod, and no record of *why*.
- **Add GitHub Actions deploy workflows now** — deferred: out of scope for this change;
  the first deployed service establishes CI (and would consume the OIDC role this creates).

## Consequences
### Positive
- A reviewable, repeatable path to dev + prod; adding an environment is a new `backend.hcl`
  + `tfvars` (+ `create_github_oidc_provider=false`).
- Least privilege composes automatically; CI needs almost no secrets.
- `terraform validate`/`fmt` run in isolation (no AWS), so the code is checkable today.

### Negative / limitations
- **Not applied anywhere.** Nothing exists in AWS until an operator runs the first apply;
  the code can drift from reality until then.
- **Two manual seams:** operator fills the blank secret keys after apply, and the
  output→GitHub-secret sync is copy-paste (no `terraform output -json | gh secret set`
  bridge). Both are discipline risks worth scripting later.
- **Single NAT in dev** (a NAT-AZ outage kills dev private egress) vs per-AZ in prod.
- **WAF is REGIONAL on the ALB**, so per-IP rules see CloudFront edge IPs; a
  CloudFront-scoped WAF is the upgrade.
- **S3 uses SSE-S3, not the CMK** (for OAC parity) — fine unless compliance needs
  customer-managed keys on object storage.
- **No VPC endpoints** (private egress rides the NAT); an easy cost/hardening win later.

## Revisit when
- We actually stand it up — the first apply will surface account-specific gaps (quotas,
  ACM certs, real `github_org`/`github_repo`).
- A third environment (e.g. staging) is needed — follow the ["Adding an environment"
  recipe](../architecture/infrastructure.md#adding-an-environment-eg-staging).
- The app gains token encryption (the KMS CMK stops being inert), real auth, or a second
  write region.
- The output→secret sync or secret population becomes a drift source — script both.
- We add GitHub Actions deploy workflows (CI) — they consume the OIDC role this creates.

## Implementation
[`infra/`](../../infra/): root `*.tf`, `backend.tf` (partial S3), `environments/{dev,prod}/`,
`scripts/{init,plan,apply,destroy}.sh`, and `modules/` (the ~15 modules above).
`scripts/rename-project.sh` renames the project identity in `infra/` too (leaving the
look-alikes) — see [`customizing-the-skeleton.md`](../processes/customizing-the-skeleton.md).

## Sources
- The "Terraform Infrastructure — Guiding Principles" blueprint (distilled from Lunchtable).
