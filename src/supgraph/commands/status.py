from __future__ import annotations

from pathlib import Path

import click

from ..engine import PlanStatus
from .base import Command


class StatusCommand(Command):
    name = "status"
    help = "Show the state of each migration."

    _STATUS_COLOR: dict[PlanStatus, str] = {
        PlanStatus.APPLIED: "green",
        PlanStatus.PENDING: "yellow",
        PlanStatus.MISSING: "red",
        PlanStatus.CHECKSUM_MISMATCH: "red",
    }

    def execute(self, *, migrations_dir: Path | None = None) -> int:
        engine = self.ctx.build_engine()
        source = self.ctx.migrations_source(migrations_dir)
        plan = engine.plan(list(source.discover()))

        if not plan:
            click.echo("No migrations found.")
            return 0

        click.echo(f"{'VERSION':<12} {'STATUS':<20} NAME")
        click.echo("─" * 70)
        for entry in plan:
            color = self._STATUS_COLOR[entry.status]
            click.echo(
                f"{entry.version:<12} "
                + click.style(f"{entry.status.value:<20}", fg=color)
                + f" {entry.name}"
            )
        return 0
