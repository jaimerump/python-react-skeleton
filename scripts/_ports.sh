#!/usr/bin/env bash
# Shared port math for the Tilt local-dev scripts. Every instance derives its ports
# from one formula so teardown/launch stay in sync; this is the single source of truth
# the Tiltfile mirrors in Starlark (keep the base ports below identical in both).
#
# Source it, then call compute_ports <instance> <increment>; it sets (and exports)
# DB_PORT, API_PORT, UI_PORT, LOCALSTACK_PORT, TILT_PORT for the given instance.
#   e.g. source scripts/_ports.sh; compute_ports 2 100   # -> API_PORT=8100, UI_PORT=5273, ...
#
# Increment is 100 (sparse, the default for `tilt up`) or 1 (dense, used by tilt-auto.sh).

# Base ports (instance 1). Offset = (instance - 1) * increment is added to each.
DB_PORT_BASE=5432
API_PORT_BASE=8000
UI_PORT_BASE=5173
LOCALSTACK_PORT_BASE=4566
TILT_PORT_BASE=10350

compute_ports() {
  local instance="${1:?compute_ports: instance required}"
  local increment="${2:?compute_ports: increment required}"
  local offset=$(( (instance - 1) * increment ))

  DB_PORT=$(( DB_PORT_BASE + offset ))
  API_PORT=$(( API_PORT_BASE + offset ))
  UI_PORT=$(( UI_PORT_BASE + offset ))
  LOCALSTACK_PORT=$(( LOCALSTACK_PORT_BASE + offset ))
  TILT_PORT=$(( TILT_PORT_BASE + offset ))

  export DB_PORT API_PORT UI_PORT LOCALSTACK_PORT TILT_PORT
}
