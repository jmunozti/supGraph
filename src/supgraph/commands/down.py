from __future__ import annotations

import click

from .base import Command


class DownCommand(Command):
    name = "down"
    help = "Remove a version from schema history (manual rollback surface)."

    def execute(self, *, version: str, skip_prompt: bool = False) -> int:
        if not skip_prompt:
            click.confirm(
                f"Remove version {version} from :_SchemaHistory? "
                "This does NOT undo the schema change — reverse it manually first.",
                abort=True,
            )
        self.ctx.build_engine().down(version)
        click.secho(f"✔ removed V{version} from history", fg="green")
        return 0
