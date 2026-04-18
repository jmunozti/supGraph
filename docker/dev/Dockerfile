# syntax=docker/dockerfile:1.9
# ──────────────────────────────────────────────────────────────────
# devcontainer — every tool the project needs, pinned.
#
# A recruiter should be able to:
#   git clone <repo> && cd neo4j && ./demo.sh
# …and have Neo4j + the migrator run end-to-end with no local install
# beyond Docker itself.
# ──────────────────────────────────────────────────────────────────

FROM python:3.12-slim-bookworm

ARG TARGETARCH=amd64
ARG UV_VERSION=0.5.4
ARG TERRAFORM_VERSION=1.9.8
ARG HELM_VERSION=3.15.4
ARG KUBECTL_VERSION=1.30.3
ARG CONFTEST_VERSION=0.54.0
ARG TFLINT_VERSION=0.53.0
ARG TFSEC_VERSION=1.28.11

ENV DEBIAN_FRONTEND=noninteractive \
    PATH="/opt/venv/bin:/root/.local/bin:${PATH}" \
    PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    UV_COMPILE_BYTECODE=1 \
    UV_LINK_MODE=copy \
    UV_PROJECT_ENVIRONMENT=/opt/venv

# ── System packages ──────────────────────────────────────────
RUN apt-get update && apt-get install -y --no-install-recommends \
      bash \
      ca-certificates \
      curl \
      git \
      gnupg \
      jq \
      make \
      openssl \
      unzip \
      vim \
      wget \
      xz-utils \
 && rm -rf /var/lib/apt/lists/*

# ── uv (Python package manager) ──────────────────────────────
COPY --from=ghcr.io/astral-sh/uv:0.5.4 /uv /usr/local/bin/uv

# ── Terraform ────────────────────────────────────────────────
RUN curl -fsSL "https://releases.hashicorp.com/terraform/${TERRAFORM_VERSION}/terraform_${TERRAFORM_VERSION}_linux_${TARGETARCH}.zip" \
      -o /tmp/terraform.zip \
 && unzip -q /tmp/terraform.zip -d /usr/local/bin \
 && rm /tmp/terraform.zip \
 && terraform version

# ── Helm ─────────────────────────────────────────────────────
RUN curl -fsSL "https://get.helm.sh/helm-v${HELM_VERSION}-linux-${TARGETARCH}.tar.gz" \
      | tar -xz -C /tmp \
 && mv "/tmp/linux-${TARGETARCH}/helm" /usr/local/bin/helm \
 && rm -rf "/tmp/linux-${TARGETARCH}" \
 && helm version --short

# ── kubectl ──────────────────────────────────────────────────
RUN curl -fsSL "https://dl.k8s.io/release/v${KUBECTL_VERSION}/bin/linux/${TARGETARCH}/kubectl" \
      -o /usr/local/bin/kubectl \
 && chmod +x /usr/local/bin/kubectl \
 && kubectl version --client

# ── conftest (OPA policy eval) ───────────────────────────────
RUN curl -fsSL "https://github.com/open-policy-agent/conftest/releases/download/v${CONFTEST_VERSION}/conftest_${CONFTEST_VERSION}_Linux_x86_64.tar.gz" \
      | tar -xz -C /usr/local/bin conftest \
 && conftest --version

# ── tflint ───────────────────────────────────────────────────
RUN curl -fsSL "https://github.com/terraform-linters/tflint/releases/download/v${TFLINT_VERSION}/tflint_linux_${TARGETARCH}.zip" \
      -o /tmp/tflint.zip \
 && unzip -q /tmp/tflint.zip -d /usr/local/bin \
 && rm /tmp/tflint.zip \
 && tflint --version

# ── tfsec ────────────────────────────────────────────────────
RUN curl -fsSL "https://github.com/aquasecurity/tfsec/releases/download/v${TFSEC_VERSION}/tfsec-linux-${TARGETARCH}" \
      -o /usr/local/bin/tfsec \
 && chmod +x /usr/local/bin/tfsec \
 && tfsec --version

# Tip: to run Cypher interactively, exec into the running neo4j container:
#   docker compose -f docker-compose.demo.yml exec neo4j \
#     cypher-shell -u neo4j -p testpassword123

# ── Pre-install Python deps for faster first-run ─────────────
WORKDIR /workspace

# Copy just the lockfile + pyproject so the deps layer caches well.
# The source is mounted at runtime from the host.
COPY pyproject.toml uv.lock README.md /workspace/
RUN uv sync --frozen --extra dev --no-install-project

# ── Friendly shell defaults ──────────────────────────────────
RUN echo 'PS1="\[\e[1;36m\]supqa-dev\[\e[0m\]:\w\$ "' >> /root/.bashrc \
 && echo 'alias ll="ls -lah"' >> /root/.bashrc \
 && echo 'cd /workspace 2>/dev/null || true' >> /root/.bashrc

LABEL org.opencontainers.image.title="supgraph-dev" \
      org.opencontainers.image.description="Devcontainer with every tool the project needs, pinned" \
      org.opencontainers.image.source="https://github.com/jmunozti/supgraph"

CMD ["bash"]
