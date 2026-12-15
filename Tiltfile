# Dev orchestrator. `tilt up` builds and runs the whole stack with hot reload:
#   postgres -> migrations -> api -> ui  (+ localstack, localstack-init, worker by default)
#
# Flags (tilt arg OR env var):
#   --instance=N        / INSTANCE=N              isolated stack N (default 1)
#   --port-increment=K  / TILT_PORT_INCREMENT=K   1 (dense) or 100 (sparse, default)
#   --no-localstack     / TILT_NO_LOCALSTACK=1    run just db+api+ui (no SQS/worker)
# e.g. `tilt up -- --instance=2` or `INSTANCE=2 tilt up`.

load('ext://dotenv', 'dotenv')
# Tilt loads the existing .env; it does NOT regenerate it. Run scripts/generate-env.sh
# yourself to (re)create .env — auto-regen on every `up` is a footgun (see docs/decisions).
if os.path.exists('.env'):
    dotenv()
else:
    warn('No .env found — run scripts/generate-env.sh. Continuing with compose defaults.')

config.define_string('instance')
config.define_string('port-increment')
config.define_bool('no-localstack')
cfg = config.parse()

instance = int(cfg.get('instance', os.getenv('INSTANCE', '1')))
increment = int(cfg.get('port-increment', os.getenv('TILT_PORT_INCREMENT', '100')))
no_localstack = cfg.get('no-localstack', os.getenv('TILT_NO_LOCALSTACK', '') == '1')

if increment not in (1, 100):
    fail('port-increment must be 1 or 100, got %d' % increment)

# Port formula — mirrors scripts/_ports.sh; keep the base ports identical in both.
offset = (instance - 1) * increment
ports = {
    'DB_PORT': 5432 + offset,
    'API_PORT': 8000 + offset,
    'UI_PORT': 5173 + offset,
    'LOCALSTACK_PORT': 4566 + offset,
}
for name, value in ports.items():
    os.putenv(name, str(value))

# Per-instance isolation: separate containers/volumes and image names.
project_name = 'app-%d' % instance
os.putenv('COMPOSE_PROJECT_NAME', project_name)
image_suffix = '' if instance == 1 else '-%d' % instance
api_image = 'app_api' + image_suffix
ui_image = 'app_ui' + image_suffix
os.putenv('API_IMAGE', api_image)
os.putenv('UI_IMAGE', ui_image)

# Overlay assembly (mirrors the compose -f stacking).
compose_files = ['docker-compose.yml']
if not no_localstack:
    compose_files.append('docker-compose.localstack.yml')
# project_name pins the Compose project (Tilt otherwise uses the dir name, breaking
# per-instance isolation and the cleanup scripts that key off app-<instance>).
docker_compose(compose_files, project_name=project_name)

# Live-update image builds. The whole repo is also bind-mounted in compose, so edits
# hot-reload either way; a manifest change (pyproject/uv.lock, package.json) falls out
# of `only`/context and triggers a normal rebuild.
docker_build(
    api_image, '.', dockerfile='./Dockerfile',
    only=['./src', './migrations', './alembic.ini', './pyproject.toml', './uv.lock'],
    live_update=[sync('./src', '/app/src')],
)
docker_build(
    ui_image, './ui', dockerfile='./ui/Dockerfile', target='dev',
    live_update=[sync('./ui/src', '/app/src')],
)

# Re-declare boot order: Tilt ignores compose depends_on *conditions*.
dc_resource('migrations', trigger_mode=TRIGGER_MODE_AUTO)
dc_resource('api', resource_deps=['migrations'])
dc_resource('ui', resource_deps=['api'])
if not no_localstack:
    dc_resource('localstack-init', trigger_mode=TRIGGER_MODE_AUTO, resource_deps=['localstack'])
    dc_resource('worker', resource_deps=['migrations', 'localstack-init'])
