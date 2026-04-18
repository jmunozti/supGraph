"""
Integration tests — require a live Neo4j reachable at NEO4J_URI.

Run with:
  NEO4J_URI=bolt://localhost:7687 NEO4J_USER=neo4j NEO4J_PASSWORD=... pytest -v
"""

from __future__ import annotations

import os
from pathlib import Path

import pytest
from neo4j import GraphDatabase

from supgraph.engine import Engine, PlanStatus
from supgraph.exceptions import HistoryInconsistencyError
from supgraph.migration import discover_migrations

pytestmark = pytest.mark.integration


def _neo4j_available() -> bool:
    return bool(os.environ.get("NEO4J_URI") and os.environ.get("NEO4J_PASSWORD"))


@pytest.fixture
def driver():
    if not _neo4j_available():
        pytest.skip("NEO4J_URI / NEO4J_PASSWORD not set")
    d = GraphDatabase.driver(
        os.environ["NEO4J_URI"],
        auth=(os.environ.get("NEO4J_USER", "neo4j"), os.environ["NEO4J_PASSWORD"]),
    )
    yield d
    d.close()


@pytest.fixture
def clean_db(driver):
    """Wipe the database before each test."""
    with driver.session() as s:
        s.run("MATCH (n) DETACH DELETE n").consume()
        for name in ["unique_schema_history_version", "unique_schema_lock_id"]:
            s.run(f"DROP CONSTRAINT {name} IF EXISTS").consume()
    yield
    with driver.session() as s:
        s.run("MATCH (n) DETACH DELETE n").consume()


@pytest.fixture
def migrations_dir(tmp_path: Path) -> Path:
    (tmp_path / "V0001__one.cypher").write_text(
        "CREATE (t:Test {version: '1'});"
    )
    (tmp_path / "V0002__two.cypher").write_text(
        "CREATE (t:Test {version: '2'});"
    )
    return tmp_path


def test_up_applies_pending_migrations(driver, clean_db, migrations_dir):
    engine = Engine.from_driver(driver, "neo4j", lock_timeout_s=30)
    migrations = discover_migrations(migrations_dir)

    applied = engine.up(migrations)
    assert len(applied) == 2

    with driver.session() as s:
        count = s.run("MATCH (t:Test) RETURN count(t) AS c").single()["c"]
    assert count == 2


def test_up_is_idempotent(driver, clean_db, migrations_dir):
    engine = Engine.from_driver(driver, "neo4j", lock_timeout_s=30)
    migrations = discover_migrations(migrations_dir)

    engine.up(migrations)
    applied_again = engine.up(migrations)
    assert applied_again == []


def test_status_flags_pending(driver, clean_db, migrations_dir):
    engine = Engine.from_driver(driver, "neo4j", lock_timeout_s=30)
    migrations = discover_migrations(migrations_dir)
    plan = engine.plan(migrations)
    assert all(p.status == PlanStatus.PENDING for p in plan)


def test_checksum_mismatch_aborts_up(driver, clean_db, migrations_dir):
    engine = Engine.from_driver(driver, "neo4j", lock_timeout_s=30)
    migrations = discover_migrations(migrations_dir)

    engine.up(migrations[:1])  # apply only V0001

    # Mutate V0001 on disk
    (migrations_dir / "V0001__one.cypher").write_text("CREATE (t:Test {version: 'mutated'});")
    mutated = discover_migrations(migrations_dir)

    with pytest.raises(HistoryInconsistencyError, match="problems"):
        engine.up(mutated)

    problems = engine.validate(mutated)
    assert any(p.status == PlanStatus.CHECKSUM_MISMATCH for p in problems)


def test_target_limits_how_far_we_apply(driver, clean_db, migrations_dir):
    engine = Engine.from_driver(driver, "neo4j", lock_timeout_s=30)
    migrations = discover_migrations(migrations_dir)

    applied = engine.up(migrations, target="0001")
    assert len(applied) == 1
    assert applied[0].version == "0001"

    plan = engine.plan(migrations)
    assert {p.version: p.status for p in plan} == {
        "0001": PlanStatus.APPLIED,
        "0002": PlanStatus.PENDING,
    }


def test_lock_prevents_concurrent_runs(driver, clean_db, migrations_dir):
    from supgraph.exceptions import LockAcquisitionError
    from supgraph.lock import Neo4jMigrationLock

    with Neo4jMigrationLock(driver, "neo4j", timeout_s=2, ttl_s=60):
        with pytest.raises(LockAcquisitionError):
            with Neo4jMigrationLock(driver, "neo4j", timeout_s=2, ttl_s=60, poll_interval_s=0.2):
                pytest.fail("should not have acquired")
