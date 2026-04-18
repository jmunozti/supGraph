#!/usr/bin/env bash
#
# dev-neo4j.sh — spin up a disposable Neo4j container for local development.
#
# Usage:
#   ./scripts/dev-neo4j.sh [-n NAME] [-p PASSWORD] [-v VERSION] [-w WAIT_SECONDS]
#
# Exits 0 on success; 1 on failure to reach a ready state.
#
set -o errexit
set -o nounset
set -o pipefail
IFS=$'\n\t'

readonly SCRIPT_NAME="${0##*/}"
readonly DEFAULT_NAME="neo4j-dev"
readonly DEFAULT_PASSWORD="testpassword123"
readonly DEFAULT_VERSION="5.22-community"
readonly DEFAULT_WAIT_S=120

# ─── logging helpers ────────────────────────────────────────────
log::info()  { printf '\033[1;34m→\033[0m %s\n'   "$*" >&2; }
log::ok()    { printf '\033[1;32m✔\033[0m %s\n'   "$*" >&2; }
log::warn()  { printf '\033[1;33m⚠\033[0m %s\n'   "$*" >&2; }
log::error() { printf '\033[1;31m✖\033[0m %s\n'   "$*" >&2; }

die() {
  log::error "$*"
  exit 1
}

usage() {
  cat <<EOF
${SCRIPT_NAME} — start a disposable Neo4j container

Usage:
  ${SCRIPT_NAME} [options]

Options:
  -n NAME        Container name           (default: ${DEFAULT_NAME})
  -p PASSWORD    Neo4j password           (default: ${DEFAULT_PASSWORD})
  -v VERSION     Neo4j image tag          (default: ${DEFAULT_VERSION})
  -w SECONDS     Max seconds to wait      (default: ${DEFAULT_WAIT_S})
  -h             Show this help

Environment variables override defaults: NEO4J_PASSWORD, NEO4J_VERSION.
EOF
}

# ─── argument parsing ───────────────────────────────────────────
parse_args() {
  name="${NAME:-${DEFAULT_NAME}}"
  password="${NEO4J_PASSWORD:-${DEFAULT_PASSWORD}}"
  version="${NEO4J_VERSION:-${DEFAULT_VERSION}}"
  wait_s="${DEFAULT_WAIT_S}"

  while getopts ":n:p:v:w:h" opt; do
    case "${opt}" in
      n) name="${OPTARG}" ;;
      p) password="${OPTARG}" ;;
      v) version="${OPTARG}" ;;
      w) wait_s="${OPTARG}" ;;
      h) usage; exit 0 ;;
      \?) die "Unknown option: -${OPTARG}" ;;
      :)  die "Option -${OPTARG} requires an argument" ;;
    esac
  done
}

# ─── core steps ─────────────────────────────────────────────────
require_docker() {
  command -v docker >/dev/null 2>&1 \
    || die "docker not found in PATH"
}

remove_existing() {
  if docker ps -a --format '{{.Names}}' | grep -qx "${name}"; then
    log::info "Removing existing container: ${name}"
    docker rm -f "${name}" >/dev/null
  fi
}

start_container() {
  log::info "Starting Neo4j ${version} as ${name}"
  docker run \
    --name "${name}" \
    --detach \
    --publish 7474:7474 \
    --publish 7687:7687 \
    --env "NEO4J_AUTH=neo4j/${password}" \
    --env "NEO4J_ACCEPT_LICENSE_AGREEMENT=yes" \
    "neo4j:${version}" >/dev/null
}

wait_ready() {
  log::info "Waiting up to ${wait_s}s for Neo4j to accept queries..."
  local deadline=$(( SECONDS + wait_s ))
  while (( SECONDS < deadline )); do
    if docker exec "${name}" \
        cypher-shell -u neo4j -p "${password}" "RETURN 1" \
        >/dev/null 2>&1; then
      return 0
    fi
    sleep 2
  done
  return 1
}

print_env() {
  cat <<EOF

${SCRIPT_NAME}: export these to use supgraph:

  export NEO4J_URI=bolt://localhost:7687
  export NEO4J_USER=neo4j
  export NEO4J_PASSWORD=${password}
EOF
}

main() {
  parse_args "$@"
  require_docker
  remove_existing
  start_container
  if wait_ready; then
    log::ok "Neo4j up on bolt://localhost:7687"
    print_env
  else
    log::error "Neo4j did not become ready within ${wait_s}s"
    docker logs --tail 40 "${name}" >&2 || true
    exit 1
  fi
}

main "$@"
