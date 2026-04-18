"""Application configuration resolved from environment variables."""

from __future__ import annotations

import os
from dataclasses import dataclass
from pathlib import Path

from .exceptions import MigratorError


def _env_int(key: str, default: int) -> int:
    raw = os.environ.get(key)
    if raw is None or raw == "":
        return default
    try:
        return int(raw)
    except ValueError as err:
        raise MigratorError(f"{key} must be an integer, got {raw!r}") from err


def _env_int_optional(key: str) -> int | None:
    raw = os.environ.get(key)
    if raw is None or raw == "":
        return None
    try:
        return int(raw)
    except ValueError as err:
        raise MigratorError(f"{key} must be an integer, got {raw!r}") from err


@dataclass(frozen=True, slots=True)
class Config:
    uri: str
    user: str
    password: str
    database: str
    migrations_dir: Path
    lock_timeout_s: int
    metrics_port: int | None

    @classmethod
    def from_env(cls, migrations_dir: Path | None = None) -> "Config":
        password = os.environ.get("NEO4J_PASSWORD")
        if not password:
            raise MigratorError(
                "NEO4J_PASSWORD is required but not set. "
                "Export it or mount it from a Kubernetes Secret."
            )

        return cls(
            uri=os.environ.get("NEO4J_URI", "bolt://localhost:7687"),
            user=os.environ.get("NEO4J_USER", "neo4j"),
            password=password,
            database=os.environ.get("NEO4J_DATABASE", "neo4j"),
            migrations_dir=migrations_dir
            or Path(os.environ.get("NEO4J_MIGRATIONS_DIR", "./migrations")),
            lock_timeout_s=_env_int("NEO4J_LOCK_TIMEOUT_S", 600),
            metrics_port=_env_int_optional("NEO4J_METRICS_PORT"),
        )
