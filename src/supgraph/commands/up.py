from __future__ import annotations

from pathlib import Path

import click

from ..exceptions import MigratorError
from .base import Command


class UpCommand(Command):
    name = "up"
    help = "Apply all pending migrations."

    def execute(
        self,
        *,
        migrations_dir: Path | None = None,
        dry_run: bool = False,
        target: str | None = None,
    ) -> int:
        engine = self.ctx.build_engine()
        source = self.ctx.migrations_source(migrations_dir)

        try:
            applied = engine.up(list(source.discover()), dry_run=dry_run, target=target)
        except MigratorError as err:
            click.secho(f"✖ {err}", fg="red", err=True)
            return 1

        if not applied:
            click.secho("✔ already up-to-date", fg="green")
            return 0

        verb = "would apply" if dry_run else "applied"
        click.secho(f"✔ {verb} {len(applied)} migration(s)", fg="green")
        return 0
