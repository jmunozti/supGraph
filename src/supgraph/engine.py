"""
Migration engine — orchestrator.

Dependency graph:

    CLI ──► Engine ──► Planner  (pure, no I/O)
                  │
                  ├─► LockProvider       (serialize across replicas)
                  ├─► StatementExecutor  (run Cypher)
                  └─► HistoryRepository  (persist results)

Engine depends only on Protocols. Concrete implementations are injected.
"""

from __future__ import annotations

import logging
import re
import time
from collections.abc import Callable
from contextlib import AbstractContextManager
from dataclasses import dataclass
from enum import Enum
from typing import Iterable, Sequence

from neo4j import Driver

from .exceptions import HistoryInconsistencyError, MigrationExecutionError
from .history import HistoryRecord, Neo4jHistoryRepository
from .lock import Neo4jMigrationLock
from .logging_setup import audit_event
from .metrics import MIGRATION_DURATION, MIGRATION_FAILURES, MIGRATIONS_APPLIED, PENDING_MIGRATIONS
from .migration import CypherStatementSplitter, Migration
from .protocols import HistoryRepository, LockProvider, StatementExecutor

log = logging.getLogger(__name__)

_VERSION_PREFIX = re.compile(r"^(\d+)(.*)$")


def _version_key(version: str) -> tuple[int, str]:
    """Numeric-first ordering so ``0010`` > ``0009`` regardless of zero-padding."""
    match = _VERSION_PREFIX.match(version)
    if match is None:
        return (0, version)
    return (int(match.group(1)), match.group(2))


# ── Plan ───────────────────────────────────────────────────────


class PlanStatus(str, Enum):
    PENDING = "pending"
    APPLIED = "applied"
    MISSING = "missing"
    CHECKSUM_MISMATCH = "checksum_mismatch"


@dataclass(frozen=True, slots=True)
class PlanEntry:
    version: str
    name: str
    status: PlanStatus
    on_disk: Migration | None = None
    recorded: HistoryRecord | None = None

    @property
    def id(self) -> str:
        return f"V{self.version}__{self.name}"

    @property
    def is_problem(self) -> bool:
        return self.status in (PlanStatus.MISSING, PlanStatus.CHECKSUM_MISMATCH)


class MigrationPlanner:
    """Pure — diff on-disk vs recorded. No I/O, fully unit-testable."""

    def plan(
        self,
        migrations: Sequence[Migration],
        recorded: Sequence[HistoryRecord],
    ) -> list[PlanEntry]:
        on_disk = {m.version: m for m in migrations}
        on_db = {r.version: r for r in recorded}

        versions = sorted(set(on_disk) | set(on_db), key=_version_key)
        return [self._classify(v, on_disk.get(v), on_db.get(v)) for v in versions]

    @staticmethod
    def _classify(
        version: str,
        migration: Migration | None,
        record: HistoryRecord | None,
    ) -> PlanEntry:
        if migration and record:
            status = (
                PlanStatus.APPLIED
                if migration.checksum == record.checksum
                else PlanStatus.CHECKSUM_MISMATCH
            )
            return PlanEntry(version, migration.name, status, migration, record)

        if record is not None:
            return PlanEntry(version, record.name, PlanStatus.MISSING, None, record)

        if migration is None:
            raise AssertionError(f"planner received nothing for version {version!r}")

        return PlanEntry(version, migration.name, PlanStatus.PENDING, migration, None)


# ── Executor ───────────────────────────────────────────────────


class Neo4jStatementExecutor:
    """
    Runs Cypher inside a single session.

    ``execute_many`` reuses one session for all statements in a migration,
    avoiding N session round-trips per file.
    """

    def __init__(self, driver: Driver, database: str) -> None:
        self._driver = driver
        self._database = database

    def execute(self, statement: str) -> None:
        with self._driver.session(database=self._database) as session:
            session.run(statement).consume()

    def execute_many(self, statements: Iterable[str]) -> None:
        with self._driver.session(database=self._database) as session:
            for stmt in statements:
                session.run(stmt).consume()


# ── Engine ─────────────────────────────────────────────────────


LockFactory = Callable[[], AbstractContextManager[LockProvider]]


class Engine:
    """Orchestrates planning, applying, and recording."""

    def __init__(
        self,
        *,
        history: HistoryRepository,
        lock_factory: LockFactory,
        executor: StatementExecutor,
        splitter: CypherStatementSplitter | None = None,
        planner: MigrationPlanner | None = None,
    ) -> None:
        self._history = history
        self._lock_factory = lock_factory
        self._executor = executor
        self._splitter = splitter or CypherStatementSplitter()
        self._planner = planner or MigrationPlanner()

    @classmethod
    def from_driver(
        cls,
        driver: Driver,
        database: str,
        *,
        lock_timeout_s: int = 600,
    ) -> "Engine":
        return cls(
            history=Neo4jHistoryRepository(driver, database),
            lock_factory=lambda: Neo4jMigrationLock(
                driver, database, timeout_s=lock_timeout_s
            ),
            executor=Neo4jStatementExecutor(driver, database),
        )

    # ── Public API ────────────────────────────────────────────
    def plan(self, migrations: Sequence[Migration]) -> list[PlanEntry]:
        self._history.bootstrap()
        return self._planner.plan(migrations, self._history.list())

    def validate(self, migrations: Sequence[Migration]) -> list[PlanEntry]:
        return [e for e in self.plan(migrations) if e.is_problem]

    def up(
        self,
        migrations: Sequence[Migration],
        *,
        dry_run: bool = False,
        target: str | None = None,
    ) -> list[PlanEntry]:
        plan = self.plan(migrations)

        problems = [e for e in plan if e.is_problem]
        if problems:
            details = ", ".join(f"{e.id} ({e.status.value})" for e in problems)
            raise HistoryInconsistencyError(
                f"Cannot apply — schema history has problems: {details}"
            )

        pending = [e for e in plan if e.status == PlanStatus.PENDING]
        if target is not None:
            target_key = _version_key(target)
            pending = [e for e in pending if _version_key(e.version) <= target_key]

        PENDING_MIGRATIONS.set(len(pending))

        if not pending:
            log.info("No pending migrations")
            return []

        if dry_run:
            for entry in pending:
                log.info("[dry-run] would apply %s", entry.id)
            return list(pending)

        with self._lock_factory():
            for entry in pending:
                if entry.on_disk is None:
                    raise RuntimeError(
                        f"Internal error: {entry.id} marked pending without on-disk file"
                    )
                self._apply_one(entry.on_disk)

        return list(pending)

    def down(self, version: str) -> None:
        """Remove a recorded migration. Does NOT undo the schema change."""
        with self._lock_factory():
            self._history.remove(version)
        log.info("Removed %s from schema history", version)
        audit_event("migration.history.remove", outcome="success", version=version)

    # ── Private ───────────────────────────────────────────────
    def _apply_one(self, migration: Migration) -> None:
        try:
            statements = self._splitter.split(migration.content)
        except Exception as err:
            MIGRATION_FAILURES.labels(
                version=migration.version, reason="parse_error"
            ).inc()
            raise MigrationExecutionError(
                f"{migration.id} could not be parsed: {err}"
            ) from err

        if not statements:
            log.warning("%s has no statements — skipping", migration.id)
            return

        log.info("Applying %s (%d statement(s))", migration.id, len(statements))
        start = time.monotonic()
        try:
            # Reuse one session for all statements in this migration.
            execute_many = getattr(self._executor, "execute_many", None)
            if callable(execute_many):
                execute_many(statements)
            else:
                for stmt in statements:
                    self._executor.execute(stmt)
        except Exception as err:
            duration_ms = int((time.monotonic() - start) * 1000)
            reason = getattr(err, "code", None) or type(err).__name__
            try:
                self._history.record(
                    version=migration.version,
                    name=migration.name,
                    checksum=migration.checksum,
                    execution_ms=duration_ms,
                    success=False,
                )
            except Exception:
                log.exception("Could not record failure in schema history")
            MIGRATION_FAILURES.labels(version=migration.version, reason=reason).inc()
            audit_event(
                "migration.apply",
                outcome="failure",
                version=migration.version,
                name=migration.name,
                checksum=migration.checksum,
                duration_ms=duration_ms,
                reason=reason,
            )
            raise MigrationExecutionError(
                f"{migration.id} failed after {duration_ms}ms: {err}"
            ) from err

        duration_s = time.monotonic() - start
        duration_ms = int(duration_s * 1000)
        self._history.record(
            version=migration.version,
            name=migration.name,
            checksum=migration.checksum,
            execution_ms=duration_ms,
            success=True,
        )
        MIGRATIONS_APPLIED.labels(version=migration.version).inc()
        MIGRATION_DURATION.labels(version=migration.version).observe(duration_s)
        log.info("✔ %s applied in %dms", migration.id, duration_ms)
        audit_event(
            "migration.apply",
            outcome="success",
            version=migration.version,
            name=migration.name,
            checksum=migration.checksum,
            duration_ms=duration_ms,
        )


__all__ = [
    "Engine",
    "LockFactory",
    "MigrationPlanner",
    "Neo4jStatementExecutor",
    "PlanEntry",
    "PlanStatus",
]
