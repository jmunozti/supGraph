"""Unit tests for the Planner — pure logic, no Neo4j needed."""

from datetime import datetime
from pathlib import Path

from supgraph.engine import MigrationPlanner, PlanStatus
from supgraph.history import HistoryRecord
from supgraph.migration import Migration


def make_migration(version: str, name: str, checksum: str = "abc") -> Migration:
    return Migration(
        version=version,
        name=name,
        path=Path(f"/fake/V{version}__{name}.cypher"),
        content="// fake",
        checksum=checksum,
    )


def make_record(version: str, name: str, checksum: str = "abc") -> HistoryRecord:
    return HistoryRecord(
        version=version,
        name=name,
        checksum=checksum,
        installed_at=datetime(2026, 1, 1),
        execution_ms=100,
        success=True,
    )


def test_plan_marks_unrecorded_migration_as_pending() -> None:
    planner = MigrationPlanner()
    plan = planner.plan([make_migration("0001", "a")], [])

    assert len(plan) == 1
    assert plan[0].status == PlanStatus.PENDING


def test_plan_marks_matching_records_as_applied() -> None:
    planner = MigrationPlanner()
    m = make_migration("0001", "a", checksum="xyz")
    r = make_record("0001", "a", checksum="xyz")

    plan = planner.plan([m], [r])

    assert plan[0].status == PlanStatus.APPLIED


def test_plan_marks_mismatched_checksum() -> None:
    planner = MigrationPlanner()
    m = make_migration("0001", "a", checksum="xyz")
    r = make_record("0001", "a", checksum="NOT_XYZ")

    plan = planner.plan([m], [r])

    assert plan[0].status == PlanStatus.CHECKSUM_MISMATCH
    assert plan[0].is_problem


def test_plan_marks_missing_file() -> None:
    """Recorded in Neo4j, but the file is gone from disk."""
    planner = MigrationPlanner()
    r = make_record("0001", "a")

    plan = planner.plan([], [r])

    assert plan[0].status == PlanStatus.MISSING
    assert plan[0].is_problem


def test_plan_sorts_by_version() -> None:
    planner = MigrationPlanner()
    plan = planner.plan(
        [make_migration("0003", "c"), make_migration("0001", "a"), make_migration("0002", "b")],
        [],
    )
    assert [e.version for e in plan] == ["0001", "0002", "0003"]


def test_plan_mixes_applied_and_pending() -> None:
    planner = MigrationPlanner()
    plan = planner.plan(
        [
            make_migration("0001", "a", checksum="A"),
            make_migration("0002", "b", checksum="B"),
            make_migration("0003", "c", checksum="C"),
        ],
        [make_record("0001", "a", checksum="A")],
    )

    statuses = {e.version: e.status for e in plan}
    assert statuses == {
        "0001": PlanStatus.APPLIED,
        "0002": PlanStatus.PENDING,
        "0003": PlanStatus.PENDING,
    }
