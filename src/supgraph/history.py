"""
Schema history stored as :_SchemaHistory nodes in Neo4j itself.

This is the Neo4j-native equivalent of Flyway's `flyway_schema_history` table.
Implemented as a Repository — the Engine depends on the :class:`HistoryRepository`
protocol, not this concrete class, so tests can substitute fakes trivially.
"""

from __future__ import annotations

from dataclasses import dataclass
from datetime import datetime
from typing import ClassVar

from neo4j import Driver


@dataclass(frozen=True, slots=True)
class HistoryRecord:
    """One applied (or failed) migration as stored in Neo4j."""

    version: str
    name: str
    checksum: str
    installed_at: datetime
    execution_ms: int
    success: bool


class Neo4jHistoryRepository:
    """Persists migration history as a :_SchemaHistory node."""

    LABEL: ClassVar[str] = "_SchemaHistory"
    CONSTRAINT_NAME: ClassVar[str] = "unique_schema_history_version"

    def __init__(self, driver: Driver, database: str) -> None:
        self._driver = driver
        self._database = database

    # ── queries (centralized so tests can inspect them) ────────────
    def _q_bootstrap(self) -> str:
        return (
            f"CREATE CONSTRAINT {self.CONSTRAINT_NAME} IF NOT EXISTS "
            f"FOR (h:{self.LABEL}) REQUIRE h.version IS UNIQUE"
        )

    def _q_list(self) -> str:
        return (
            f"MATCH (h:{self.LABEL}) "
            "RETURN h.version AS version, h.name AS name, h.checksum AS checksum, "
            "       h.installedAt AS installedAt, h.executionMs AS executionMs, "
            "       h.success AS success "
            "ORDER BY h.version ASC"
        )

    def _q_upsert(self) -> str:
        return (
            f"MERGE (h:{self.LABEL} {{version: $version}}) "
            "SET h.name = $name, "
            "    h.checksum = $checksum, "
            "    h.installedAt = datetime(), "
            "    h.executionMs = $executionMs, "
            "    h.success = $success"
        )

    def _q_remove(self) -> str:
        return f"MATCH (h:{self.LABEL} {{version: $version}}) DELETE h"

    # ── public API ────────────────────────────────────────────────
    def bootstrap(self) -> None:
        with self._driver.session(database=self._database) as session:
            session.run(self._q_bootstrap()).consume()

    def list(self) -> list[HistoryRecord]:
        with self._driver.session(database=self._database) as session:
            data = session.run(self._q_list()).data()

        return [self._to_record(row) for row in data]

    def record(
        self,
        *,
        version: str,
        name: str,
        checksum: str,
        execution_ms: int,
        success: bool,
    ) -> None:
        with self._driver.session(database=self._database) as session:
            session.run(
                self._q_upsert(),
                version=version,
                name=name,
                checksum=checksum,
                executionMs=execution_ms,
                success=success,
            ).consume()

    def remove(self, version: str) -> None:
        with self._driver.session(database=self._database) as session:
            session.run(self._q_remove(), version=version).consume()

    # ── helpers ───────────────────────────────────────────────────
    @staticmethod
    def _to_record(row: dict) -> HistoryRecord:
        installed = row.get("installedAt")
        if installed is None:
            raise ValueError(
                f"Corrupt :_SchemaHistory row (no installedAt) for version={row.get('version')!r}"
            )
        if hasattr(installed, "to_native"):
            installed = installed.to_native()
        return HistoryRecord(
            version=row["version"],
            name=row["name"],
            checksum=row["checksum"],
            installed_at=installed,
            execution_ms=row["executionMs"],
            success=row["success"],
        )


__all__ = ["HistoryRecord", "Neo4jHistoryRepository"]
