"""Prometheus metrics — lazy-initialized to avoid duplicate-registration errors."""

from __future__ import annotations

from prometheus_client import (
    CollectorRegistry,
    Counter,
    Gauge,
    Histogram,
    start_http_server,
)


# Dedicated registry keeps module re-imports (e.g. under pytest with reloads)
# from raising "Duplicated timeseries". For scraping, prometheus_client's
# default registry is still used by start_http_server — so we unify both.
REGISTRY = CollectorRegistry(auto_describe=True)

MIGRATIONS_APPLIED = Counter(
    "supgraph_migrations_applied_total",
    "Total migrations successfully applied",
    ["version"],
    registry=REGISTRY,
)

MIGRATION_FAILURES = Counter(
    "supgraph_migration_failures_total",
    "Total migration failures",
    ["version", "reason"],
    registry=REGISTRY,
)

MIGRATION_DURATION = Histogram(
    "supgraph_migration_duration_seconds",
    "Migration execution duration",
    ["version"],
    buckets=(0.01, 0.05, 0.1, 0.5, 1, 5, 10, 30, 60, 300, 600),
    registry=REGISTRY,
)

PENDING_MIGRATIONS = Gauge(
    "supgraph_pending_migrations",
    "Number of migrations pending",
    registry=REGISTRY,
)


def start_metrics_server(port: int) -> None:
    """Start the Prometheus HTTP exporter on ``port`` (blocking-free)."""
    start_http_server(port, registry=REGISTRY)


__all__ = [
    "MIGRATIONS_APPLIED",
    "MIGRATION_DURATION",
    "MIGRATION_FAILURES",
    "PENDING_MIGRATIONS",
    "REGISTRY",
    "start_metrics_server",
]
