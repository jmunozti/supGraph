#!/usr/bin/env bash
#
# smoke-test.sh — full end-to-end test of the migrator against a live Neo4j.
#
# Usage:
#   NEO4J_URI=bolt://localhost:7687 NEO4J_USER=neo4j NEO4J_PASSWORD=... \
#     ./scripts/smoke-test.sh
#
# Steps:
#   1. status  (before)   — all migrations should be pending
#   2. up                 — apply all
#   3. status  (after)    — all applied
#   4. validate           — clean
#   5. up                 — no-op (idempotency proof)
#
set -o errexit
set -o nounset
set -o pipefail
IFS=$'\n\t'

readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly PROJECT_ROOT="$(dirname "${SCRIPT_DIR}")"

log::section() { printf '\n\033[1m─── %s ─%s\033[0m\n' "$1" "$(printf -- '─%.0s' {1..50})"; }
log::ok()      { printf '\033[1;32m✔\033[0m %s\n' "$*"; }
log::fail()    { printf '\033[1;31m✖\033[0m %s\n' "$*" >&2; exit 1; }

: "${NEO4J_URI:=bolt://localhost:7687}"
: "${NEO4J_USER:=neo4j}"
: "${NEO4J_PASSWORD:?NEO4J_PASSWORD must be set}"
: "${NEO4J_MIGRATIONS_DIR:=${PROJECT_ROOT}/examples/migrations}"

export NEO4J_URI NEO4J_USER NEO4J_PASSWORD NEO4J_MIGRATIONS_DIR

command -v supgraph >/dev/null 2>&1 \
  || log::fail "supgraph not on PATH — did you run 'pip install -e .'?"

[[ -d "${NEO4J_MIGRATIONS_DIR}" ]] \
  || log::fail "migrations dir not found: ${NEO4J_MIGRATIONS_DIR}"

cd "${PROJECT_ROOT}"

log::section "status (before)"
supgraph status

log::section "up"
supgraph up

log::section "status (after)"
supgraph status

log::section "validate"
supgraph validate

log::section "re-run (should be no-op)"
supgraph up

echo
log::ok "smoke test passed"
