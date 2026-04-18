"""Scaffold a new migration file. Pure filesystem — does not need a driver."""

from __future__ import annotations

import re
from dataclasses import dataclass
from pathlib import Path

import click


@dataclass(frozen=True, slots=True)
class NewMigrationRequest:
    name: str
    directory: Path


class MigrationScaffolder:
    """Picks the next version number and writes a stub migration."""

    _FILENAME_RE = re.compile(r"^V(\d+)__", re.IGNORECASE)
    _NON_SLUG = re.compile(r"[^a-z0-9]+")

    def scaffold(self, req: NewMigrationRequest) -> Path:
        req.directory.mkdir(parents=True, exist_ok=True)
        slug = self._slugify(req.name)

        # Retry on collision — two concurrent `new` invocations could otherwise
        # both resolve the same version from a stale glob snapshot.
        last_err: FileExistsError | None = None
        for _ in range(5):
            version = self._next_version(req.directory)
            path = req.directory / f"V{version}__{slug}.cypher"
            try:
                with path.open("x", encoding="utf-8") as fh:
                    fh.write(self._template(version, slug))
                return path
            except FileExistsError as err:
                last_err = err
                continue

        raise last_err  # type: ignore[misc]

    def _next_version(self, directory: Path) -> str:
        numeric_versions: list[int] = []
        for f in directory.glob("V*.cypher"):
            match = self._FILENAME_RE.match(f.name)
            if match:
                try:
                    numeric_versions.append(int(match.group(1)))
                except ValueError:
                    continue
        next_num = (max(numeric_versions) + 1) if numeric_versions else 1
        return f"{next_num:04d}"

    @classmethod
    def _slugify(cls, name: str) -> str:
        slug = cls._NON_SLUG.sub("_", name.lower()).strip("_")
        return slug or "migration"

    @staticmethod
    def _template(version: str, slug: str) -> str:
        return (
            f"// V{version}__{slug}.cypher\n"
            f"// Describe what this migration does and why.\n\n"
            f"// Example:\n"
            f"// CREATE CONSTRAINT IF NOT EXISTS FOR (u:User) REQUIRE u.email IS UNIQUE;\n"
        )


class NewCommand:
    """Doesn't need a CommandContext since it's pure filesystem."""

    name = "new"
    help = "Scaffold a new migration file with the next version number."

    def __init__(self, scaffolder: MigrationScaffolder | None = None) -> None:
        self._scaffolder = scaffolder or MigrationScaffolder()

    def execute(self, *, name: str, migrations_dir: Path) -> int:
        path = self._scaffolder.scaffold(NewMigrationRequest(name=name, directory=migrations_dir))
        click.secho(f"✔ created {path}", fg="green")
        return 0
