"""
Distributed migration lock backed by a singleton Neo4j node.

Why not APOC? `apoc.lock.*` locks at the procedure-call level — scoped to a
single Cypher query. We need a lock that survives across *multiple* queries
(the whole migration run), so we use a MERGE-on-a-unique-constraint pattern.
"""

from __future__ import annotations

import os
import random
import socket
import time
import uuid
from contextlib import AbstractContextManager
from dataclasses import dataclass
from typing import ClassVar, Self

from neo4j import Driver

from .exceptions import LockAcquisitionError


@dataclass(frozen=True, slots=True)
class LockHolder:
    """Unique identifier for a lock acquirer (hostname:pid:random)."""

    value: str

    @classmethod
    def generate(cls) -> "LockHolder":
        return cls(f"{socket.gethostname()}:{os.getpid()}:{uuid.uuid4().hex[:8]}")


class Neo4jMigrationLock(AbstractContextManager["Neo4jMigrationLock"]):
    """Context-manager lock. ``with Neo4jMigrationLock(...): ...``"""

    LABEL: ClassVar[str] = "_SchemaLock"
    SINGLETON_ID: ClassVar[str] = "singleton"
    CONSTRAINT_NAME: ClassVar[str] = "unique_schema_lock_id"

    def __init__(
        self,
        driver: Driver,
        database: str,
        *,
        timeout_s: int = 600,
        ttl_s: int = 900,
        poll_interval_s: float = 1.0,
        holder: LockHolder | None = None,
    ) -> None:
        self._driver = driver
        self._database = database
        self._timeout_s = timeout_s
        self._ttl_s = ttl_s
        self._poll_interval_s = poll_interval_s
        self._holder = holder or LockHolder.generate()
        self._acquired = False

    @property
    def holder(self) -> str:
        return self._holder.value

    # ── public API ────────────────────────────────────────────────
    def bootstrap(self) -> None:
        with self._driver.session(database=self._database) as session:
            session.run(
                f"CREATE CONSTRAINT {self.CONSTRAINT_NAME} IF NOT EXISTS "
                f"FOR (l:{self.LABEL}) REQUIRE l.id IS UNIQUE"
            ).consume()

    def __enter__(self) -> Self:
        self.bootstrap()
        deadline = time.monotonic() + self._timeout_s

        while True:
            if self._try_acquire():
                self._acquired = True
                return self
            if time.monotonic() >= deadline:
                current = self._current_holder()
                raise LockAcquisitionError(
                    f"Could not acquire migration lock within {self._timeout_s}s "
                    f"(held by {current!r})"
                )
            # Jitter avoids thundering-herd across replicas polling in sync.
            time.sleep(self._poll_interval_s * (0.5 + random.random()))

    def __exit__(self, exc_type, exc_val, exc_tb) -> None:
        if self._acquired:
            self._release()
            self._acquired = False

    # ── internals ────────────────────────────────────────────────
    def _try_acquire(self) -> bool:
        cypher = f"""
            MERGE (l:{self.LABEL} {{id: $id}})
            ON CREATE SET l.holder = $holder,
                          l.acquiredAt = datetime(),
                          l.expiresAt = datetime() + duration({{seconds: $ttl}})
            WITH l, (l.holder = $holder OR l.expiresAt < datetime()) AS canTake
            WHERE canTake
            SET l.holder = $holder,
                l.acquiredAt = datetime(),
                l.expiresAt = datetime() + duration({{seconds: $ttl}})
            RETURN l.holder AS holder
        """
        with self._driver.session(database=self._database) as session:
            result = session.run(
                cypher,
                id=self.SINGLETON_ID,
                holder=self._holder.value,
                ttl=self._ttl_s,
            ).single()

        return result is not None and result["holder"] == self._holder.value

    def _release(self) -> None:
        try:
            with self._driver.session(database=self._database) as session:
                session.run(
                    f"MATCH (l:{self.LABEL} {{id: $id}}) "
                    "WHERE l.holder = $holder DELETE l",
                    id=self.SINGLETON_ID,
                    holder=self._holder.value,
                ).consume()
        except Exception:
            # Don't mask the real failure that's propagating out of __exit__;
            # the lock will be reclaimable once its TTL expires.
            import logging
            logging.getLogger(__name__).exception("Failed to release migration lock")

    def _current_holder(self) -> str | None:
        with self._driver.session(database=self._database) as session:
            row = session.run(
                f"MATCH (l:{self.LABEL} {{id: $id}}) RETURN l.holder AS holder",
                id=self.SINGLETON_ID,
            ).single()
        return row["holder"] if row else None


__all__ = ["LockHolder", "Neo4jMigrationLock"]
