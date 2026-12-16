# Customizing the skeleton for a real application

This repo ships as a generic skeleton whose project identity is the placeholder name
**`app`**. Before you build on it, rename `app` to your real project name everywhere it
denotes identity — the Python package, the `APP_` env prefix, Docker images, the Compose
project, the Postgres DB and SQS queue names, shared paths, and display titles.

Run this **once, right after cloning the skeleton**, on a clean tree, as its own commit so
the rename is easy to review and revert.

## The one trap: `app` the name vs. `app` the variable

The string `app` appears in places that are **not** the project name and must be left
alone. The rename is built around this distinction:

| Leave alone (NOT the project name) | Why |
|---|---|
| the ASGI callable `app` — `app = create_app()`, `app.add_middleware(...)`, `app: FastAPI`, `mount_all_routers(app)`, test fixtures | a conventional variable name; renaming it buys nothing and breaks nothing |
| `/app`, `/app/.venv`, `/app/node_modules` | the container working directory, internal to the image |
| `appuser` | the non-root OS user in the API image |
| the React `App` / `AppLayout` components, and `ui/src/app/` (incl. `ui/index.html`'s `/src/app/main.tsx`) | the **frontend's own** feature folder — unrelated to the Python package `src/app/` |
| `ui/package.json` `"name": "ui"` | already not `app` |

The rename below is safe because it targets only *unambiguous* forms of the project name
(`app.api`/`app.lib`/`app.worker`, `APP_`, `app_api`, `src/app`, `5432/app`, …) — none of
which ever match the items above.

## Naming scheme

Pick one token `<name>` matching `^[a-z][a-z0-9_]*$` (a valid Python identifier, also safe
for Docker/DNS). Everything derives from it:

| Form | Example (`acme`) | Used for |
|---|---|---|
| `<name>` | `acme` | Python package, Postgres DB, image/project/queue stems, `~/.<name>` |
| `<NAME>_` | `ACME_` | env-var prefix (replaces `APP_`) |
| `<Name>` | `Acme` | display titles (API title, HTML `<title>`, README H1) |

## Quick path — the helper script

```bash
scripts/rename-project.sh acme --dry-run   # preview every change, touching nothing
scripts/rename-project.sh acme             # apply (requires a clean git tree)
```

Then:

```bash
git diff                       # review
uv sync                        # regenerate uv.lock under the new package name
mv ~/.app ~/.acme              # only if you use the shared secrets dir (scripts/generate-env.sh)
scripts/tilt-cleanup.sh -v     # drop old-named volumes so the new Postgres DB name takes effect
scripts/generate-env.sh && tilt up
```

> **Why `tilt-cleanup.sh -v`:** the Postgres volume was created with the DB named `app`.
> Renaming `POSTGRES_DB` only creates the new DB on a *fresh* volume, so drop the old one.
> (Safe here — you have no real data yet.)

The script refuses to run if `src/app` is already gone (already renamed) or the git tree is
dirty. `--dry-run` skips both checks so you can preview any time.

## Full inventory (what the script changes)

If you ever rename by hand, or want to audit the script, this is the complete set. Each row
is an unambiguous pattern → replacement.

### Python package `app` → `<name>`
- **Directory:** `git mv src/app src/<name>` (do this first).
- **Imports / module paths:** `app.api`, `app.lib`, `app.worker` → `<name>.…` across all
  `*.py` (`src/`, `tests/`, `migrations/env.py`), plus `src/app` → `src/<name>` and the UI
  doc-comment refs `app/api/…` → `<name>/api/…`.
- **`pyproject.toml`:** `name = "app"`; `worker = "app.worker.__main__:main"`; hatch
  `packages = ["src/app"]`; mypy `packages = ["app"]`; import-linter `root_packages =
  ["app"]` and the `source_modules`/`forbidden_modules` lists.
- **Runtime commands** (`Dockerfile`, both `docker-compose*.yml`, `README.md`,
  `docs/architecture/backend.md`): `uvicorn app.api.main:app` → `uvicorn <name>.api.main:app`
  (the module path changes; the trailing `:app` ASGI callable stays), `python -m app.worker`
  → `python -m <name>.worker`.

### Env-var prefix `APP_` → `<NAME>_`
`src/app/lib/config/settings.py` (`env_prefix`), every `APP_*` in `.env.example`, both
`docker-compose*.yml`, the error strings in `settings.py` / `worker/main.py`, the
`APP_DATABASE_URL` test in `tests/integration/`, and the docs that mention them.

### Infra identity
- **Images:** `app_api` → `<name>_api`, `app_ui` → `<name>_ui` (compose `${API_IMAGE:-…}` /
  `${UI_IMAGE:-…}` defaults; `Tiltfile` `api_image`/`ui_image`).
- **Compose project prefix** `app-<instance>` → `<name>-<instance>`: `Tiltfile`
  (`project_name`), `scripts/tilt-cleanup.sh`, `scripts/tilt-cleanup-all.sh`. These must stay
  in sync (the cleanup scripts key off the project name Tilt sets).
- **Shared secrets path** `~/.app/.env` → `~/.<name>/.env`: `scripts/generate-env.sh`.
- **ngrok log** `/tmp/ngrok-app.log` → `/tmp/ngrok-<name>.log`: `scripts/tilt-ngrok.sh`.

### Datastore / resources
- **Postgres DB** `app` → `<name>`: `POSTGRES_DB` and the `…:5432/app` tail of
  `APP_DATABASE_URL` in both compose files, `.env.example`, and the default in
  `src/app/lib/config/database_settings.py`.
- **SQS queues** `app-jobs` / `app-jobs-dlq` → `<name>-jobs` / `<name>-jobs-dlq`:
  `docker-compose.localstack.yml` (queue creation + env URLs) and `.env.example`.

### Terraform (`infra/`)
The script also renames the project identity in the Terraform tree:
- `project` + `github_repo` defaults in `infra/variables.tf`.
- `github_repo` in `infra/environments/*/terraform.tfvars`.
- `app-terraform-state` / `app-terraform-locks` state-backend names in
  `infra/environments/*/backend.hcl`.

It deliberately **leaves the look-alikes** (not the project name, like the ASGI `app`
variable): the `aws_secretsmanager_secret.app` Terraform resource label and the lowercase
`app` / `-app` descriptors in `modules/kms` and `modules/vpc`. The infra isn't stood up, so
nothing deployed depends on these yet — but keeping them consistent makes the first apply
clean. (`APP_*` task-definition env var names are renamed by the env-prefix rule above.)

### Display / branding
- API title `title="app API"` → `title="<Name> API"` (`src/app/api/main.py`).
- HTML `<title>app</title>` → `<title><Name></title>` (`ui/index.html`).
- README H1 `# app` → `# <name>`.
- UI localStorage keys `app:theme` / `app:auth-token` → `<name>:…`
  (`ui/src/shared/theme/`, `ui/src/shared/auth/`).

## Verify

```bash
# No project-name references should remain (only KEEP items — ASGI var, /app, appuser,
# ui/src/app, and the infra look-alikes: the aws_secretsmanager_secret.app resource label
# and the lowercase app/-app descriptors in infra/modules/kms + infra/modules/vpc):
grep -rnI 'app' --exclude-dir=.git .

uv sync && uv run ruff check . && uv run mypy src && uv run lint-imports && uv run pytest
scripts/generate-env.sh && tilt up      # stack comes up under project <name>-1, images <name>_api/<name>_ui
curl -fsS localhost:8000/ready          # {"status":"ok"}
```

After this, update `README.md` / `docs/` prose and this skeleton's ADRs to describe *your*
application, and delete the worked `health` example feature once you have real endpoints.
