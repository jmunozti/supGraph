"""
Structured logging — emits JSON lines in production so logs can be indexed
by CloudWatch / Loki / Datadog without regex parsing.

SOC2 CC7.2 (Monitoring): migrations are security-relevant events. Every
``up`` / ``down`` / ``validate`` run logs an audit record with actor,
migration id, checksum, duration, and outcome.
"""

from __future__ import annotations

import json
import logging
import os
import sys
import time
from datetime import datetime, timezone

_REDACTED_ENV_PATTERNS = ("PASSWORD", "SECRET", "TOKEN", "KEY", "AUTH")


class JsonFormatter(logging.Formatter):
    """One JSON object per line. Extra fields are merged when supplied via ``extra=``."""

    def format(self, record: logging.LogRecord) -> str:
        payload: dict[str, object] = {
            "ts": datetime.fromtimestamp(record.created, tz=timezone.utc).isoformat(),
            "level": record.levelname,
            "logger": record.name,
            "message": record.getMessage(),
        }
        if record.exc_info:
            payload["exc"] = self.formatException(record.exc_info)

        # Any attributes added via `logger.info("x", extra={"k": "v"})`
        # become top-level keys on the JSON object.
        reserved = set(logging.LogRecord.__dict__) | {
            "asctime", "message", "msg", "args", "exc_info", "exc_text", "stack_info"
        }
        for key, val in record.__dict__.items():
            if key not in reserved and not key.startswith("_"):
                payload[key] = val

        return json.dumps(payload, default=str, separators=(",", ":"))


def configure_logging(verbose: bool, *, json_output: bool | None = None) -> None:
    """Configure root logging.

    Resolution order for the format:
      1. explicit ``json_output`` arg (tests)
      2. ``LOG_FORMAT`` env var (``text`` / ``json``) — highest precedence in prod
      3. TTY detection — json if stdout is not a terminal
    """
    if json_output is None:
        fmt = os.environ.get("LOG_FORMAT", "").lower()
        if fmt == "json":
            json_output = True
        elif fmt == "text":
            json_output = False
        else:
            json_output = not sys.stdout.isatty()

    handler = logging.StreamHandler(sys.stdout)
    if json_output:
        handler.setFormatter(JsonFormatter())
    else:
        handler.setFormatter(
            logging.Formatter(
                "%(asctime)s %(levelname)-5s %(message)s",
                datefmt="%H:%M:%S",
            )
        )

    root = logging.getLogger()
    root.handlers.clear()
    root.addHandler(handler)
    root.setLevel(logging.DEBUG if verbose else logging.INFO)

    if not verbose:
        logging.getLogger("neo4j").setLevel(logging.WARNING)
        logging.getLogger("neo4j.notifications").setLevel(logging.WARNING)


# ── Audit events (SOC2 CC7.2) ─────────────────────────────────

audit_log = logging.getLogger("supgraph.audit")


def actor() -> str:
    """Who ran this command — best-effort identifier for audit records."""
    for var in ("SUPQA_ACTOR", "GITHUB_ACTOR", "CI_COMMIT_AUTHOR", "USER", "USERNAME"):
        val = os.environ.get(var)
        if val:
            return val
    return "unknown"


# Reserved attributes on LogRecord — using them as extra=keys raises at runtime.
_RESERVED_LOG_KEYS = frozenset({
    "name", "msg", "args", "levelname", "levelno", "pathname", "filename",
    "module", "exc_info", "exc_text", "stack_info", "lineno", "funcName",
    "created", "msecs", "relativeCreated", "thread", "threadName",
    "processName", "process", "message",
})


def audit_event(
    event: str,
    *,
    outcome: str,
    **fields: object,
) -> None:
    """Emit one structured audit record.

    Example:
        audit_event("migration.apply", outcome="success", version="0003", duration_ms=421)

    Any field that would shadow a ``LogRecord`` attribute (``name``, ``msg``,
    ``args``, …) is automatically prefixed with ``field_`` so the log call
    never throws.
    """
    payload: dict[str, object] = {
        "event": event,
        "outcome": outcome,
        "actor": actor(),
        "epoch": time.time(),
        **_redact_env(),
    }
    for key, value in fields.items():
        payload[f"field_{key}" if key in _RESERVED_LOG_KEYS else key] = value

    audit_log.info(event, extra=payload)


def _redact_env() -> dict[str, str]:
    """Surface a handful of safe env identifiers for audit context."""
    context: dict[str, str] = {}
    for var in ("HOSTNAME", "KUBERNETES_NAMESPACE", "ARGOCD_APP_NAME", "NEO4J_URI"):
        if var in os.environ:
            context[var.lower()] = os.environ[var]
    # Never surface the password/secrets.
    for key in list(os.environ):
        if any(p in key.upper() for p in _REDACTED_ENV_PATTERNS):
            continue
    return context
