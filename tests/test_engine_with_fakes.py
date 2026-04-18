"""
Engine tests that use in-memory fakes — no Neo4j required.

Proves the Protocol-based DI: we pass fakes that satisfy the protocols,
no `implements` declaration needed.
"""

from __future__ import annotations

from datetime import datetime
from pathlib import Path

import pytest

from supgraph.engine import Engine, PlanStatus
from supgraph.exceptions import HistoryInconsistencyError
from supgraph.history import HistoryRecord
from supgraph.migration import Migration


# ── Fakes ───────────────────────────────────────────────────────


class FakeHistory:
    def __init__(self) -> None:
        self._records: dict[str, HistoryRecord] = {}
        self.bootstrap_calls = 0

    def bootstrap(self) -> None:
        self.bootstrap_calls += 1

    def list(self) -> list[HistoryRecord]:
        return sorted(self._records.values(), key=lambda r: r.version)

    def record(self, *, version, name, checksum, execution_ms, success) -> None:
        self._records[version] = HistoryRecord(
            version=version,
            name=name,
            checksum=checksum,
            installed_at=datetime.now(),
            execution_ms=execution_ms,
            success=success,
        )

    def remove(self, version: str) -> None:
        self._records.pop(version, None)


class FakeLock:
    def __init__(self) -> None:
        self.entered = 0
        self.exited = 0

    def __enter__(self):
        self.entered += 1
        return self

    def __exit__(self, *args):
        self.exited += 1


class FakeExecutor:
    def __init__(self) -> None:
        self.statements: list[str] = []

    def execute(self, statement: str) -> None:
        self.statements.append(statement)


# ── Helpers ────────────────────────────────────────────────────


def mk(version: str, name: str, body: str, checksum: str | None = None) -> Migration:
    return Migration(
        version=version,
        name=name,
        path=Path(f"/fake/V{version}__{name}.cypher"),
        content=body,
        checksum=checksum or f"chk-{version}",
    )


@pytest.fixture
def engine_fixtures():
    hist = FakeHistory()
    lock = FakeLock()
    exec_ = FakeExecutor()
    engine = Engine(
        history=hist,
        lock_factory=lambda: lock,
        executor=exec_,
    )
    return engine, hist, lock, exec_


# ── Tests ──────────────────────────────────────────────────────


def test_up_runs_all_pending_statements_in_order(engine_fixtures) -> None:
    engine, hist, lock, exec_ = engine_fixtures
    migs = [
        mk("0001", "a", "CREATE (:A); CREATE (:B);"),
        mk("0002", "b", "CREATE (:C);"),
    ]

    applied = engine.up(migs)

    assert [e.version for e in applied] == ["0001", "0002"]
    assert exec_.statements == ["CREATE (:A)", "CREATE (:B)", "CREATE (:C)"]
    assert lock.entered == 1 and lock.exited == 1
    assert len(hist.list()) == 2


def test_up_is_idempotent(engine_fixtures) -> None:
    engine, _, _, exec_ = engine_fixtures
    migs = [mk("0001", "a", "CREATE (:A);")]

    engine.up(migs)
    exec_.statements.clear()
    applied = engine.up(migs)

    assert applied == []
    assert exec_.statements == []


def test_up_aborts_on_checksum_mismatch(engine_fixtures) -> None:
    engine, hist, lock, exec_ = engine_fixtures
    engine.up([mk("0001", "a", "CREATE (:A);", checksum="good")])

    exec_.statements.clear()

    with pytest.raises(HistoryInconsistencyError):
        engine.up([mk("0001", "a", "CREATE (:A);", checksum="bad")])

    assert exec_.statements == []  # nothing executed after the abort


def test_dry_run_does_not_execute(engine_fixtures) -> None:
    engine, hist, lock, exec_ = engine_fixtures
    migs = [mk("0001", "a", "CREATE (:A);")]

    applied = engine.up(migs, dry_run=True)

    assert len(applied) == 1
    assert exec_.statements == []
    assert lock.entered == 0
    assert hist.list() == []


def test_target_limits_scope(engine_fixtures) -> None:
    engine, hist, _, _ = engine_fixtures
    migs = [
        mk("0001", "a", "CREATE (:A);"),
        mk("0002", "b", "CREATE (:B);"),
        mk("0003", "c", "CREATE (:C);"),
    ]

    engine.up(migs, target="0002")
    plan = engine.plan(migs)

    statuses = {e.version: e.status for e in plan}
    assert statuses == {
        "0001": PlanStatus.APPLIED,
        "0002": PlanStatus.APPLIED,
        "0003": PlanStatus.PENDING,
    }


def test_validate_returns_problems_only(engine_fixtures) -> None:
    engine, hist, _, _ = engine_fixtures
    engine.up([mk("0001", "a", "CREATE (:A);", checksum="good")])

    problems = engine.validate([mk("0001", "a", "CREATE (:A);", checksum="bad")])

    assert len(problems) == 1
    assert problems[0].status == PlanStatus.CHECKSUM_MISMATCH
