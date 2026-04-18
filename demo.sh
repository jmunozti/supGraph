#!/usr/bin/env bash
#
# demo.sh — zero-install entry point.
#
# Requirements on the host:
#   - Docker + docker compose (or docker-compose)
#
# Usage:
#   ./demo.sh            run the end-to-end smoke test
#   ./demo.sh shell      drop into a dev shell with every tool preinstalled
#   ./demo.sh clean      tear down (stops containers + wipes Neo4j volume)
#   ./demo.sh help       this help
#
set -o errexit
set -o nounset
set -o pipefail
IFS=$'\n\t'

readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "${SCRIPT_DIR}"

# ─── logging ────────────────────────────────────────────────
log::info()  { printf '\033[1;34m→\033[0m %s\n'   "$*" >&2; }
log::ok()    { printf '\033[1;32m✔\033[0m %s\n'   "$*" >&2; }
log::error() { printf '\033[1;31m✖\033[0m %s\n'   "$*" >&2; }

die() { log::error "$*"; exit 1; }

# ─── compose wrapper ────────────────────────────────────────
# Older Docker ships `docker-compose` (binary); newer ships `docker compose`.
# Normalize so the rest of the script doesn't care.
export DOCKER_API_VERSION="${DOCKER_API_VERSION:-1.44}"

compose() {
  if docker compose version >/dev/null 2>&1; then
    docker compose -f docker-compose.demo.yml "$@"
  elif command -v docker-compose >/dev/null 2>&1; then
    docker-compose -f docker-compose.demo.yml "$@"
  else
    die "docker compose not found. Install Docker Desktop or docker-compose."
  fi
}

# ─── preflight ─────────────────────────────────────────────
preflight() {
  command -v docker >/dev/null 2>&1 \
    || die "Docker is not installed. Install from https://docs.docker.com/get-docker/"

  docker info >/dev/null 2>&1 \
    || die "Docker daemon is not running. Start Docker first."
}

# ─── commands ──────────────────────────────────────────────
cmd::demo() {
  preflight
  log::info "Building dev image (first run may take ~2 min)..."
  compose --profile demo build
  log::info "Starting Neo4j + running migrator demo..."
  compose --profile demo up --abort-on-container-exit --exit-code-from demo
  local rc=$?
  compose --profile demo down >/dev/null 2>&1 || true
  if [[ $rc -eq 0 ]]; then
    log::ok "Demo succeeded."
  fi
  return $rc
}

cmd::shell() {
  preflight
  log::info "Building dev image..."
  compose --profile dev build
  log::info "Neo4j starts alongside. Every tool (terraform, helm, uv, kubectl, conftest, tfsec, tflint) is on PATH."
  log::info "Run 'make help' inside to see available targets."
  echo ""
  compose --profile dev run --rm dev
}

cmd::clean() {
  log::info "Stopping containers + wiping Neo4j volume..."
  compose --profile demo down -v 2>/dev/null || true
  compose --profile dev down -v 2>/dev/null || true
  docker rmi supgraph-dev:latest 2>/dev/null || true
  log::ok "Clean."
}

cmd::help() {
  cat <<EOF
demo.sh — zero-install runner for supgraph

Requires only Docker on the host.

Commands:
  ./demo.sh             Run the end-to-end smoke test (Neo4j + migrations).
  ./demo.sh shell       Open a dev shell with every tool preinstalled.
  ./demo.sh clean       Stop everything and wipe the Neo4j volume.
  ./demo.sh help        Show this help.

Inside the dev shell, all Make targets work — see 'make help'.
EOF
}

# ─── dispatch ──────────────────────────────────────────────
main() {
  local cmd="${1:-demo}"
  case "$cmd" in
    demo|run|"")   cmd::demo ;;
    shell|bash|sh) cmd::shell ;;
    clean|down)    cmd::clean ;;
    help|-h|--help) cmd::help ;;
    *) die "Unknown command: $cmd  (try 'help')" ;;
  esac
}

main "$@"
