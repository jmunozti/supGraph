# syntax=docker/dockerfile:1.9
# ──────────────────────────────────────────────────────────────────
# supgraph — multi-stage build with uv for reproducible deps.
#
#   stage 1 (uv)      — pulls the uv binary from the upstream image
#   stage 2 (builder) — `uv sync --frozen` installs pinned deps into a venv
#   stage 3 (runtime) — copies only the venv + source into a slim image
#
# Builds are reproducible because deps resolve from uv.lock, not PyPI HEAD.
# ──────────────────────────────────────────────────────────────────

ARG PYTHON_VERSION=3.12

# ── uv binary stage ──────────────────────────────────────────────
FROM ghcr.io/astral-sh/uv:0.5.4 AS uv

# ── Builder ──────────────────────────────────────────────────────
FROM python:${PYTHON_VERSION}-slim-bookworm AS builder
COPY --from=uv /uv /usr/local/bin/uv

ENV UV_COMPILE_BYTECODE=1 \
    UV_LINK_MODE=copy \
    UV_PYTHON_DOWNLOADS=never \
    UV_PROJECT_ENVIRONMENT=/opt/venv

WORKDIR /app

# Layer 1: install deps from the lockfile.
# Source is NOT yet copied — mutating src/ must not invalidate the deps layer.
COPY pyproject.toml uv.lock README.md ./
RUN uv sync --frozen --no-install-project --no-dev

# Layer 2: install the project itself.
COPY src ./src
RUN uv sync --frozen --no-dev

# Strip caches to keep the venv lean.
RUN find /opt/venv -type d -name "__pycache__" -prune -exec rm -rf {} + && \
    find /opt/venv -type d -name "tests" -prune -exec rm -rf {} +

# ── Runtime ──────────────────────────────────────────────────────
FROM python:${PYTHON_VERSION}-slim-bookworm AS runtime

ARG BUILD_DATE
ARG VCS_REF
ARG VERSION=0.1.0
LABEL org.opencontainers.image.title="supgraph" \
      org.opencontainers.image.description="GitOps-native Cypher migration runner for Neo4j on Kubernetes" \
      org.opencontainers.image.version="${VERSION}" \
      org.opencontainers.image.created="${BUILD_DATE}" \
      org.opencontainers.image.revision="${VCS_REF}" \
      org.opencontainers.image.source="https://github.com/jmunozti/supgraph" \
      org.opencontainers.image.licenses="MIT" \
      org.opencontainers.image.base.name="python:${PYTHON_VERSION}-slim-bookworm"

ARG APP_UID=10001
ARG APP_GID=10001
RUN groupadd --system --gid ${APP_GID} migrator && \
    useradd --system --uid ${APP_UID} --gid ${APP_GID} --shell /sbin/nologin --no-create-home migrator

COPY --from=builder --chown=${APP_UID}:${APP_GID} /opt/venv /opt/venv

ENV PATH="/opt/venv/bin:${PATH}" \
    PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    NEO4J_URI="bolt://neo4j:7687" \
    NEO4J_MIGRATIONS_DIR="/migrations"

WORKDIR /app
USER ${APP_UID}:${APP_GID}

HEALTHCHECK --interval=30s --timeout=5s --start-period=5s --retries=3 \
    CMD ["supgraph", "--version"]

ENTRYPOINT ["supgraph"]
CMD ["status"]
