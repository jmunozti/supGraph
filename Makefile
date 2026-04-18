# ──────────────────────────────────────────────────────────────
# supgraph — task runner
#
# `make help` lists all available targets with one-line descriptions.
# Each target's doc-comment starts with `## ` after the colon.
#
# Python deps are managed with uv (https://github.com/astral-sh/uv).
# ──────────────────────────────────────────────────────────────

.DEFAULT_GOAL := help
.SHELLFLAGS   := -eu -o pipefail -c
SHELL         := bash

# ── Config (override on the command line: `make up PASSWORD=...`) ──
PROJECT      ?= supgraph
IMAGE        ?= $(PROJECT)
TAG          ?= dev
VERSION      ?= 0.1.0

VENV         ?= .venv
UV           ?= uv
PY           := $(VENV)/bin/python
PYTEST       := $(VENV)/bin/pytest
RUFF         := $(VENV)/bin/ruff
MYPY         := $(VENV)/bin/mypy
CLI          := $(VENV)/bin/supgraph

NEO4J_URI      ?= bolt://localhost:7687
NEO4J_USER     ?= neo4j
NEO4J_PASSWORD ?= testpassword123
MIGRATIONS_DIR ?= $(CURDIR)/examples/migrations

export NEO4J_URI NEO4J_USER NEO4J_PASSWORD
export DOCKER_API_VERSION ?= 1.44

# ── Colors ────────────────────────────────────────────────────
CYAN    := \033[1;36m
GREEN   := \033[1;32m
YELLOW  := \033[1;33m
RESET   := \033[0m

.PHONY: help
help: ## Show this help
	@awk 'BEGIN {FS = ":.*?## "} \
	     /^[a-zA-Z0-9_.-]+:.*?## / { \
	       printf "  $(CYAN)%-22s$(RESET) %s\n", $$1, $$2 \
	     } \
	     /^## ---/ { printf "\n$(YELLOW)%s$(RESET)\n", substr($$0, 7) }' \
	  $(MAKEFILE_LIST)

## --- Setup ---

.PHONY: check-uv
check-uv:
	@command -v $(UV) >/dev/null || { \
	  echo "$(YELLOW)uv not found.$(RESET) Install with: curl -LsSf https://astral.sh/uv/install.sh | sh"; \
	  exit 1; }

.PHONY: install
install: check-uv ## Sync the venv from uv.lock (incl. dev deps)
	@$(UV) sync --extra dev
	@echo "$(GREEN)✔$(RESET) $(VENV) ready (uv sync)"

.PHONY: lock
lock: check-uv ## Regenerate uv.lock from pyproject.toml
	@$(UV) lock
	@echo "$(GREEN)✔$(RESET) uv.lock updated"

.PHONY: upgrade
upgrade: check-uv ## Upgrade all deps to latest compatible versions
	@$(UV) lock --upgrade
	@$(UV) sync --extra dev
	@echo "$(GREEN)✔$(RESET) deps upgraded; review uv.lock diff"

.PHONY: clean
clean: ## Remove venv, caches, build artifacts
	@rm -rf $(VENV) .pytest_cache .mypy_cache .ruff_cache \
	        dist build *.egg-info src/*.egg-info \
	        .terraform .terraform.lock.hcl tfplan
	@find . -type d -name __pycache__ -prune -exec rm -rf {} +
	@echo "$(GREEN)✔$(RESET) cleaned"

## --- Lint & test ---

.PHONY: lint
lint: install ## Ruff + mypy on src/ and tests/
	@$(RUFF) check src tests
	@$(MYPY) src

.PHONY: fmt
fmt: install ## Format with ruff
	@$(RUFF) format src tests
	@$(RUFF) check --fix src tests

.PHONY: test
test: install ## Run the full test suite (unit + integration, requires Neo4j)
	@$(PYTEST) -v

.PHONY: test-unit
test-unit: install ## Run only unit tests (no Neo4j needed)
	@$(PYTEST) -v -m "not integration" \
	  --ignore=tests/test_engine_integration.py

## --- Local Neo4j ---

.PHONY: neo4j-up
neo4j-up: ## Start a disposable Neo4j container
	@NEO4J_PASSWORD=$(NEO4J_PASSWORD) ./scripts/dev-neo4j.sh

.PHONY: neo4j-down
neo4j-down: ## Stop the local Neo4j container
	@docker rm -f neo4j-dev 2>/dev/null || true
	@echo "$(GREEN)✔$(RESET) Neo4j stopped"

.PHONY: neo4j-reset
neo4j-reset: ## Wipe Neo4j data + drop migrator constraints
	@docker exec neo4j-dev cypher-shell -u $(NEO4J_USER) -p $(NEO4J_PASSWORD) \
	  "MATCH (n) DETACH DELETE n; \
	   DROP CONSTRAINT unique_schema_history_version IF EXISTS; \
	   DROP CONSTRAINT unique_schema_lock_id IF EXISTS;" >/dev/null
	@echo "$(GREEN)✔$(RESET) Neo4j wiped"

## --- Migrator CLI ---

.PHONY: status
status: install ## Show migration status
	@NEO4J_MIGRATIONS_DIR=$(MIGRATIONS_DIR) $(CLI) status

.PHONY: up
up: install ## Apply all pending migrations
	@NEO4J_MIGRATIONS_DIR=$(MIGRATIONS_DIR) $(CLI) up

.PHONY: validate
validate: install ## Validate schema history is clean
	@NEO4J_MIGRATIONS_DIR=$(MIGRATIONS_DIR) $(CLI) validate

.PHONY: smoke
smoke: install ## End-to-end smoke test against the example migrations
	@NEO4J_MIGRATIONS_DIR=$(MIGRATIONS_DIR) \
	  PATH="$(CURDIR)/$(VENV)/bin:$$PATH" ./scripts/smoke-test.sh

## --- Docker ---

.PHONY: docker-build
docker-build: ## Build the migrator image
	@docker build \
	  --build-arg VERSION=$(VERSION) \
	  --build-arg BUILD_DATE=$$(date -u +%Y-%m-%dT%H:%M:%SZ) \
	  --build-arg VCS_REF=$$(git rev-parse --short HEAD 2>/dev/null || echo "none") \
	  -t $(IMAGE):$(TAG) .
	@echo "$(GREEN)✔$(RESET) built $(IMAGE):$(TAG)"

.PHONY: docker-run
docker-run: ## Run the migrator image against local Neo4j (network=host) — pass ARGS="..."
	@docker run --rm --network host \
	  -v $(MIGRATIONS_DIR):/migrations:ro \
	  -e NEO4J_URI=$(NEO4J_URI) \
	  -e NEO4J_USER=$(NEO4J_USER) \
	  -e NEO4J_PASSWORD=$(NEO4J_PASSWORD) \
	  $(IMAGE):$(TAG) $(ARGS)

.PHONY: docker-size
docker-size: ## Show image size
	@docker images $(IMAGE):$(TAG) \
	  --format '{{.Repository}}:{{.Tag}}  {{.Size}}'

## --- Infra ---

ENV ?= dev  # override: `make tf-plan ENV=staging`

.PHONY: tf-fmt
tf-fmt: ## terraform fmt -recursive (whole tree)
	@terraform -chdir=terraform fmt -recursive

.PHONY: tf-validate
tf-validate: ## Validate every stack + environment + example
	@for dir in terraform/stack terraform/environments/dev terraform/environments/staging terraform/environments/prod terraform/examples/minimal terraform/examples/complete; do \
	  printf "  %-40s " "$$dir"; \
	  (cd $$dir && terraform init -backend=false >/dev/null 2>&1 && terraform validate 2>&1 | grep -E 'Success|Error' | head -1) || exit 1; \
	done

.PHONY: tf-test
tf-test: ## Run terraform test (native + mock_provider)
	@cd terraform/stack && terraform init -backend=false >/dev/null && terraform test

.PHONY: tf-plan
tf-plan: ## terraform plan for ENV (default: dev)
	@cd terraform/environments/$(ENV) && terraform init && terraform plan

.PHONY: helm-lint
helm-lint: ## Helm lint + dry render
	@helm lint charts/supgraph
	@helm template charts/supgraph >/dev/null && \
	  echo "$(GREEN)✔$(RESET) helm template renders cleanly"

## --- CI (mirrors .github/workflows/ci.yml) ---

.PHONY: ci
ci: lint test-unit tf-validate helm-lint docker-build ## Run everything CI runs (without Neo4j)
	@echo ""
	@echo "$(GREEN)✔$(RESET) CI checks passed locally"
