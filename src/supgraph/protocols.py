"""
Protocols describe what the Engine needs from its collaborators.

Using structural typing (`typing.Protocol`) instead of abstract base classes
gives us Go-style duck-typed interfaces without coupling implementations to
a hierarchy. Tests can substitute fakes that match the shape; no `implements`
required.
"""

from __future__ import annotations

from datetime import datetime
from typing import Protocol, Sequence, runtime_checkable


class Migration(Protocol):
    """A parsed migration ready to apply."""

    version: str
    name: str
    content: str
    checksum: str

    @property
    def id(self) -> str: ...  # noqa: E704


class HistoryRecord(Protocol):
    """A single row in the schema history."""

    version: str
    name: str
    checksum: str
    installed_at: datetime
    execution_ms: int
    success: bool


@runtime_checkable
class MigrationSource(Protocol):
    """Where migrations come from (filesystem, configmap, HTTP, ...)."""

    def discover(self) -> Sequence[Migration]:
        """Return all migrations in deterministic version order."""
        ...


@runtime_checkable
class HistoryRepository(Protocol):
    """Reads and writes the schema history."""

    def bootstrap(self) -> None:
        """Ensure the underlying schema is ready (idempotent)."""
        ...

    def list(self) -> list[HistoryRecord]:
        ...

    def record(
        self,
        *,
        version: str,
        name: str,
        checksum: str,
        execution_ms: int,
        success: bool,
    ) -> None:
        ...

    def remove(self, version: str) -> None:
        ...


@runtime_checkable
class LockProvider(Protocol):
    """Provides a mutex for serializing migration runs across replicas."""

    def __enter__(self) -> "LockProvider": ...  # noqa: E704
    def __exit__(self, exc_type, exc_val, exc_tb) -> None: ...  # noqa: E704


@runtime_checkable
class StatementExecutor(Protocol):
    """Executes Cypher statements against a live Neo4j database."""

    def execute(self, statement: str) -> None:
        ...
