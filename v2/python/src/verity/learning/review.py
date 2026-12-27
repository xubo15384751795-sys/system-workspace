"""Learning / Audit sidecar: read-only review of committed runs."""

from __future__ import annotations

import json
import sqlite3
from datetime import UTC, datetime

from verity.contracts import ReviewResult
from verity.store import Store


def review(store: Store) -> ReviewResult:
    """Summarize stored run history without affecting the main pipeline."""
    current = store.get_pointer("current")
    total = 0
    official = 0
    diagnostic = 0
    with sqlite3.connect(store.db_path) as conn:
        rows = conn.execute("SELECT payload_json FROM runs").fetchall()
        total = len(rows)
        for (raw,) in rows:
            payload = json.loads(raw)
            if payload.get("mode") == "official" and payload.get("official_publish_allowed"):
                official += 1
            else:
                diagnostic += 1

    notes: list[str] = []
    if current is None:
        notes.append("No official run has been promoted to current yet.")
    return ReviewResult(
        reviewed_at=datetime.now(UTC),
        current_run_id=current["run_id"] if current else None,
        total_runs=total,
        official_runs=official,
        diagnostic_runs=diagnostic,
        notes=notes,
    )
