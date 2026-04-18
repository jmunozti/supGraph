from __future__ import annotations

from pathlib import Path

import click

from .base import Command


class ValidateCommand(Command):
    name = "validate"
    help = "Exit non-zero if schema history has problems (CI gate)."

    def execute(self, *, migrations_dir: Path | None = None) -> int:
        engine = self.ctx.build_engine()
        source = self.ctx.migrations_source(migrations_dir)
        problems = engine.validate(list(source.discover()))

        if not problems:
            click.secho("✔ schema history is clean", fg="green")
            return 0

        for entry in problems:
            click.secho(f"✖ {entry.id} — {entry.status.value}", fg="red", err=True)
        return 1
