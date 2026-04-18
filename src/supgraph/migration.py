"""Migration domain model and file parsing."""

from __future__ import annotations

import hashlib
import re
from dataclasses import dataclass
from pathlib import Path
from typing import ClassVar, Iterable

from .exceptions import MigrationFileError


@dataclass(frozen=True, slots=True)
class Migration:
    """A parsed migration ready to apply. Immutable by design."""

    version: str
    name: str
    path: Path
    content: str
    checksum: str

    @property
    def id(self) -> str:
        return f"V{self.version}__{self.name}"

    @property
    def version_key(self) -> tuple[int, str]:
        """Sortable key that handles unpadded numeric versions correctly.

        Falls back to lexicographic ordering for non-numeric suffixes.
        """
        match = re.match(r"^(\d+)(.*)$", self.version)
        if match is None:
            return (0, self.version)
        return (int(match.group(1)), match.group(2))


class ChecksumStrategy:
    """Computes stable checksums regardless of OS line endings or BOM."""

    @staticmethod
    def of(text: str) -> str:
        # Normalize line endings + strip BOM. Trailing whitespace kept —
        # a file ending in "\n" must differ from one that doesn't.
        normalized = text.replace("\r\n", "\n").lstrip("\ufeff")
        return hashlib.sha256(normalized.encode("utf-8")).hexdigest()


class MigrationParser:
    """Parses a single `.cypher` file into a :class:`Migration`."""

    # V<digits>__<slug>.cypher — digits only, for predictable sorting.
    FILENAME_PATTERN: ClassVar[re.Pattern[str]] = re.compile(
        r"^V(?P<version>\d+)__(?P<name>[\w-]+)\.cypher$",
    )

    def __init__(self, checksum_strategy: ChecksumStrategy | None = None) -> None:
        self._checksum = checksum_strategy or ChecksumStrategy()

    def parse(self, path: Path) -> Migration:
        match = self.FILENAME_PATTERN.match(path.name)
        if match is None:
            raise MigrationFileError(
                f"{path.name}: does not match V<digits>__<name>.cypher "
                "(e.g. V0001__init_constraints.cypher)"
            )
        try:
            content = path.read_text(encoding="utf-8")
        except OSError as err:
            raise MigrationFileError(f"{path}: cannot read ({err})") from err

        return Migration(
            version=match.group("version"),
            name=match.group("name"),
            path=path,
            content=content,
            checksum=self._checksum.of(content),
        )


class FilesystemMigrationSource:
    """:class:`MigrationSource` backed by a directory of `V*.cypher` files."""

    def __init__(self, root: Path, *, parser: MigrationParser | None = None) -> None:
        self._root = root
        self._parser = parser or MigrationParser()

    def discover(self) -> list[Migration]:
        if not self._root.exists():
            raise MigrationFileError(f"Migrations directory not found: {self._root}")

        files = sorted(self._root.glob("V*.cypher"))
        migrations = [self._parser.parse(p) for p in files]
        self._assert_unique(migrations)
        # Deterministic order by numeric version key.
        migrations.sort(key=lambda m: m.version_key)
        return migrations

    @staticmethod
    def _assert_unique(migrations: Iterable[Migration]) -> None:
        seen: dict[str, Path] = {}
        for m in migrations:
            if m.version in seen:
                raise MigrationFileError(
                    f"Duplicate version {m.version} — "
                    f"{m.path.name} and {seen[m.version].name}"
                )
            seen[m.version] = m.path


class CypherStatementSplitter:
    """
    Splits a Cypher script into individual statements.

    Aware of `;` separators, `//` line comments, `/* */` block comments,
    and string literals with `'`, `"`, and backtick delimiters.

    Raises :class:`MigrationFileError` on unterminated strings/block comments.
    """

    _QUOTE_CHARS = ("'", '"', "`")

    def split(self, cypher: str) -> list[str]:
        statements: list[str] = []
        current: list[str] = []
        in_string: str | None = None
        i = 0
        text = cypher
        text_len = len(text)

        while i < text_len:
            ch = text[i]
            nxt = text[i + 1] if i + 1 < text_len else ""

            if in_string is None:
                if ch == "/" and nxt == "/":
                    while i < text_len and text[i] != "\n":
                        i += 1
                    continue
                if ch == "/" and nxt == "*":
                    close = text.find("*/", i + 2)
                    if close == -1:
                        raise MigrationFileError("unterminated /* block comment */")
                    i = close + 2
                    continue
                if ch in self._QUOTE_CHARS:
                    in_string = ch
                    current.append(ch)
                    i += 1
                    continue
                if ch == ";":
                    stmt = "".join(current).strip()
                    if stmt:
                        statements.append(stmt)
                    current = []
                    i += 1
                    continue
                current.append(ch)
                i += 1
            else:
                # Inside a string literal.
                current.append(ch)
                # Backticks don't honor backslash escapes (identifier literals).
                if ch == "\\" and nxt and in_string != "`":
                    current.append(nxt)
                    i += 2
                    continue
                if ch == in_string:
                    in_string = None
                i += 1

        if in_string is not None:
            raise MigrationFileError(f"unterminated {in_string!r} string literal")

        tail = "".join(current).strip()
        if tail:
            statements.append(tail)
        return statements


# ── Convenience facade for tests and scripts ──────────────────


def sha256(text: str) -> str:
    return ChecksumStrategy.of(text)


def discover_migrations(root: Path) -> list[Migration]:
    return FilesystemMigrationSource(root).discover()


_DEFAULT_SPLITTER = CypherStatementSplitter()


def split_statements(cypher: str) -> list[str]:
    return _DEFAULT_SPLITTER.split(cypher)


__all__ = [
    "ChecksumStrategy",
    "CypherStatementSplitter",
    "FilesystemMigrationSource",
    "Migration",
    "MigrationParser",
    "discover_migrations",
    "sha256",
    "split_statements",
]
