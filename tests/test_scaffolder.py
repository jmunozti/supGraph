"""Unit tests for the MigrationScaffolder — filesystem only, no network."""

from pathlib import Path

from supgraph.commands.new import MigrationScaffolder, NewMigrationRequest


def test_first_migration_is_v0001(tmp_path: Path) -> None:
    s = MigrationScaffolder()
    path = s.scaffold(NewMigrationRequest(name="init", directory=tmp_path))

    assert path.name == "V0001__init.cypher"
    assert path.exists()


def test_increments_from_highest_existing_version(tmp_path: Path) -> None:
    (tmp_path / "V0001__foo.cypher").write_text("// foo")
    (tmp_path / "V0007__bar.cypher").write_text("// bar")

    s = MigrationScaffolder()
    path = s.scaffold(NewMigrationRequest(name="new one", directory=tmp_path))

    assert path.name == "V0008__new_one.cypher"


def test_slugifies_name(tmp_path: Path) -> None:
    s = MigrationScaffolder()
    path = s.scaffold(NewMigrationRequest(name="Add  User!@#Index", directory=tmp_path))

    assert path.name == "V0001__add_user_index.cypher"


def test_creates_directory_if_missing(tmp_path: Path) -> None:
    nested = tmp_path / "does" / "not" / "exist"
    s = MigrationScaffolder()
    path = s.scaffold(NewMigrationRequest(name="init", directory=nested))

    assert path.exists()
    assert nested.exists()


def test_stub_has_descriptive_header(tmp_path: Path) -> None:
    s = MigrationScaffolder()
    path = s.scaffold(NewMigrationRequest(name="init", directory=tmp_path))

    content = path.read_text()
    assert "V0001__init" in content
    assert "Example:" in content
