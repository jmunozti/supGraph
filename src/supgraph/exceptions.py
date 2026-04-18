"""Typed exceptions — so callers can catch specific failure modes."""


class MigratorError(Exception):
    """Base class for all migrator errors."""


class MigrationFileError(MigratorError):
    """A migration file on disk is invalid or unreadable."""


class HistoryInconsistencyError(MigratorError):
    """The schema history contains drift that must be resolved manually."""


class MigrationExecutionError(MigratorError):
    """A Cypher statement raised a driver error."""


class LockAcquisitionError(MigratorError):
    """Could not acquire the migration lock within the timeout."""
