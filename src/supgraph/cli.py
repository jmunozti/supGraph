"""Click entry point — thin layer that delegates to Command classes."""

from __future__ import annotations

import sys
from contextlib import contextmanager
from pathlib import Path
from typing import Iterator

import click
from neo4j import GraphDatabase

from .commands import (
    CommandContext,
    DownCommand,
    NewCommand,
    StatusCommand,
    UpCommand,
    ValidateCommand,
)
from .config import Config
from .logging_setup import configure_logging
from .metrics import start_metrics_server


# ── Context management ──────────────────────────────────────────


@contextmanager
def command_context(migrations_dir: Path | None = None) -> Iterator[CommandContext]:
    """Resolve config, open the driver, yield a context, always close."""
    cfg = Config.from_env(migrations_dir=migrations_dir)
    if cfg.metrics_port is not None:
        start_metrics_server(cfg.metrics_port)

    driver = GraphDatabase.driver(cfg.uri, auth=(cfg.user, cfg.password))
    try:
        yield CommandContext(config=cfg, driver=driver)
    finally:
        driver.close()


# ── Click group + subcommands ──────────────────────────────────


@click.group(context_settings={"help_option_names": ["-h", "--help"]})
@click.option("-v", "--verbose", is_flag=True, help="Enable DEBUG logging.")
@click.version_option(package_name="supgraph")
def cli(verbose: bool) -> None:
    """GitOps-native Cypher migration tool for Neo4j."""
    configure_logging(verbose)


_DIR_OPTION = click.option(
    "-d",
    "--dir",
    "migrations_dir",
    type=click.Path(path_type=Path, file_okay=False),
    help="Migrations directory (overrides NEO4J_MIGRATIONS_DIR).",
)


@cli.command(help=UpCommand.help)
@_DIR_OPTION
@click.option("--dry-run", is_flag=True, help="Print plan without executing.")
@click.option("--target", help="Apply up to this version inclusive.")
def up(migrations_dir: Path | None, dry_run: bool, target: str | None) -> None:
    with command_context(migrations_dir) as ctx:
        code = UpCommand(ctx).execute(
            migrations_dir=migrations_dir, dry_run=dry_run, target=target
        )
    sys.exit(code)


@cli.command(help=StatusCommand.help)
@_DIR_OPTION
def status(migrations_dir: Path | None) -> None:
    with command_context(migrations_dir) as ctx:
        code = StatusCommand(ctx).execute(migrations_dir=migrations_dir)
    sys.exit(code)


@cli.command(help=ValidateCommand.help)
@_DIR_OPTION
def validate(migrations_dir: Path | None) -> None:
    with command_context(migrations_dir) as ctx:
        code = ValidateCommand(ctx).execute(migrations_dir=migrations_dir)
    sys.exit(code)


@cli.command(help=DownCommand.help)
@click.argument("version")
@click.option("--yes", is_flag=True, help="Skip confirmation prompt.")
def down(version: str, yes: bool) -> None:
    with command_context() as ctx:
        code = DownCommand(ctx).execute(version=version, skip_prompt=yes)
    sys.exit(code)


@cli.command(help=NewCommand.help)
@click.argument("name")
@click.option(
    "-d",
    "--dir",
    "migrations_dir",
    type=click.Path(path_type=Path, file_okay=False),
    default="./migrations",
    show_default=True,
)
def new(name: str, migrations_dir: Path) -> None:
    code = NewCommand().execute(name=name, migrations_dir=migrations_dir)
    sys.exit(code)


def main() -> None:
    cli(prog_name="supgraph")


if __name__ == "__main__":
    main()
