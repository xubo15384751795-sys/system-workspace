"""ACID run ledger and atomic current pointer backed by SQLite WAL.

Replaces the legacy filesystem two-phase publish transaction with a single
embedded database transaction. Large tabular datasets stay as immutable
Parquet files referenced by relative path and SHA-256 digest.
"""

from __future__ import annotations

import hashlib
import json
import sqlite3
from datetime import UTC, datetime
from pathlib import Path
from typing import Any


class Store:
    def __init__(self, db_path: Path) -> None:
        self.db_path = db_path
        self.db_path.parent.mkdir(parents=True, exist_ok=True)
        self._init_schema()

    def _connect(self) -> sqlite3.Connection:
        conn = sqlite3.connect(self.db_path)
        conn.row_factory = sqlite3.Row
        conn.execute("PRAGMA journal_mode=WAL")
        conn.execute("PRAGMA foreign_keys=ON")
        return conn

    def _init_schema(self) -> None:
        with self._connect() as conn:
            conn.executescript(
                """
                CREATE TABLE IF NOT EXISTS runs (
                    run_id TEXT PRIMARY KEY,
                    status TEXT NOT NULL,
                    created_at TEXT NOT NULL,
                    payload_json TEXT NOT NULL
                );
                CREATE TABLE IF NOT EXISTS artifacts (
                    run_id TEXT NOT NULL,
                    name TEXT NOT NULL,
                    path TEXT NOT NULL,
                    sha256 TEXT NOT NULL,
                    PRIMARY KEY (run_id, name),
                    FOREIGN KEY (run_id) REFERENCES runs(run_id)
                );
                CREATE TABLE IF NOT EXISTS pointers (
                    name TEXT PRIMARY KEY,
                    run_id TEXT NOT NULL,
                    updated_at TEXT NOT NULL,
                    FOREIGN KEY (run_id) REFERENCES runs(run_id)
                );
                """
            )

    def commit_run(
        self,
        *,
        run_id: str,
        payload: dict[str, Any],
        artifacts: dict[str, Path] | None = None,
        promote_pointer: str | None = "current",
    ) -> None:
        """Atomically record a run, register its artifacts, and advance pointer.

        Callers MUST finish writing all immutable versioned Parquet/artifact files
        before calling this method; SQLite WAL only makes the metadata and pointer
        update atomic.
        """
        now = datetime.now(UTC).isoformat()
        with self._connect() as conn:
            conn.execute(
                "INSERT INTO runs (run_id, status, created_at, payload_json) VALUES (?, ?, ?, ?)",
                (run_id, "committed", now, json.dumps(payload, sort_keys=True)),
            )
            for name, path in (artifacts or {}).items():
                digest = hashlib.sha256(path.read_bytes()).hexdigest()
                conn.execute(
                    "INSERT INTO artifacts (run_id, name, path, sha256) VALUES (?, ?, ?, ?)",
                    (run_id, name, str(path), digest),
                )
            if promote_pointer is not None:
                conn.execute(
                    """
                    INSERT INTO pointers (name, run_id, updated_at)
                    VALUES (?, ?, ?)
                    ON CONFLICT(name) DO UPDATE SET
                        run_id = excluded.run_id,
                        updated_at = excluded.updated_at
                    """,
                    (promote_pointer, run_id, now),
                )

    def get_pointer(self, name: str = "current") -> dict[str, Any] | None:
        with self._connect() as conn:
            row = conn.execute(
                """
                SELECT p.name, p.run_id, p.updated_at, r.status, r.payload_json
                FROM pointers p
                JOIN runs r ON r.run_id = p.run_id
                WHERE p.name = ?
                """,
                (name,),
            ).fetchone()
            if row is None:
                return None
            return {
                "name": row["name"],
                "run_id": row["run_id"],
                "updated_at": row["updated_at"],
                "status": row["status"],
                "payload": json.loads(row["payload_json"]),
            }
