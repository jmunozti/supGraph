from pathlib import Path

import pytest

from supgraph.exceptions import MigrationFileError
from supgraph.migration import (
    MigrationParser,
    discover_migrations,
    sha256,
    split_statements,
)


def test_parse_extracts_version_and_name(tmp_path: Path) -> None:
    p = tmp_path / "V0001__init_constraints.cypher"
    p.write_text("CREATE CONSTRAINT foo IF NOT EXISTS FOR (n:X) REQUIRE n.id IS UNIQUE;")
    m = MigrationParser().parse(p)
    assert m.version == "0001"
    assert m.name == "init_constraints"
    assert m.id == "V0001__init_constraints"
    assert m.checksum == sha256(p.read_text())


def test_from_path_rejects_bad_names(tmp_path: Path) -> None:
    bad = tmp_path / "01-init.cypher"
    bad.write_text("// nope")
    with pytest.raises(MigrationFileError):
        MigrationParser().parse(bad)


def test_discover_rejects_duplicate_versions(tmp_path: Path) -> None:
    (tmp_path / "V001__a.cypher").write_text("// a")
    (tmp_path / "V001__b.cypher").write_text("// b")
    with pytest.raises(MigrationFileError, match="Duplicate version"):
        discover_migrations(tmp_path)


def test_discover_sorts_by_filename(tmp_path: Path) -> None:
    (tmp_path / "V0002__b.cypher").write_text("// b")
    (tmp_path / "V0001__a.cypher").write_text("// a")
    (tmp_path / "V0003__c.cypher").write_text("// c")
    result = discover_migrations(tmp_path)
    assert [m.version for m in result] == ["0001", "0002", "0003"]


def test_checksum_is_stable_across_line_endings() -> None:
    a = "MATCH (n) RETURN n;\n"
    b = "MATCH (n) RETURN n;\r\n"
    assert sha256(a) == sha256(b)


def test_checksum_changes_when_content_changes() -> None:
    assert sha256("A;") != sha256("B;")


def test_split_statements_basic() -> None:
    cypher = "CREATE (a:A); CREATE (b:B);"
    assert split_statements(cypher) == ["CREATE (a:A)", "CREATE (b:B)"]


def test_split_statements_ignores_semicolons_in_strings() -> None:
    cypher = 'CREATE (a:A {note: "a;b"}); CREATE (b:B);'
    assert split_statements(cypher) == [
        'CREATE (a:A {note: "a;b"})',
        "CREATE (b:B)",
    ]


def test_split_statements_ignores_single_line_comments() -> None:
    cypher = """
    // create A
    CREATE (a:A);
    // create B - with; semicolon
    CREATE (b:B);
    """
    assert split_statements(cypher) == ["CREATE (a:A)", "CREATE (b:B)"]


def test_split_statements_ignores_block_comments() -> None:
    cypher = "/* multi;line */CREATE (a:A); CREATE (b:B);"
    assert split_statements(cypher) == ["CREATE (a:A)", "CREATE (b:B)"]


def test_split_statements_final_statement_without_semicolon() -> None:
    cypher = "CREATE (a:A); CREATE (b:B)"
    assert split_statements(cypher) == ["CREATE (a:A)", "CREATE (b:B)"]


def test_split_statements_handles_backticks() -> None:
    cypher = "CREATE (`a;b`:A); CREATE (c:B);"
    assert split_statements(cypher) == ["CREATE (`a;b`:A)", "CREATE (c:B)"]


def test_split_statements_raises_on_unterminated_block_comment() -> None:
    with pytest.raises(MigrationFileError, match="unterminated"):
        split_statements("CREATE (a:A); /* oh no")


def test_split_statements_raises_on_unterminated_string() -> None:
    with pytest.raises(MigrationFileError, match="unterminated"):
        split_statements("CREATE (a:A {note: 'unclosed")


def test_version_key_sorts_numerically() -> None:
    from supgraph.migration import Migration

    def m(v: str) -> Migration:
        from pathlib import Path
        return Migration(version=v, name="x", path=Path(f"/V{v}__x.cypher"), content="", checksum="")

    versions = ["0010", "0002", "0001", "0100", "9"]
    sorted_versions = sorted(versions, key=lambda v: m(v).version_key)
    assert sorted_versions == ["0001", "0002", "9", "0010", "0100"]
