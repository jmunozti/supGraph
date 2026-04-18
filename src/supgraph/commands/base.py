"""Command pattern — each CLI subcommand is a class with a single `execute()`."""

from __future__ import annotations

from abc import ABC, abstractmethod
from dataclasses import dataclass
from pathlib import Path
from typing import ClassVar

from neo4j import Driver

from ..config import Config
from ..engine import Engine
from ..migration import FilesystemMigrationSource


@dataclass(slots=True)
class CommandContext:
    """Shared dependencies injected into every command."""

    config: Config
    driver: Driver

    def build_engine(self) -> Engine:
        return Engine.from_driver(
            self.driver,
            self.config.database,
            lock_timeout_s=self.config.lock_timeout_s,
        )

    def migrations_source(self, override: Path | None = None) -> FilesystemMigrationSource:
        return FilesystemMigrationSource(override or self.config.migrations_dir)


class Command(ABC):
    """Abstract base for CLI subcommands."""

    name: ClassVar[str] = ""
    help: ClassVar[str] = ""

    def __init__(self, ctx: CommandContext) -> None:
        self.ctx = ctx

    @abstractmethod
    def execute(self, *args, **kwargs) -> int:
        """Return the process exit code (0 = success)."""
        raise NotImplementedError
