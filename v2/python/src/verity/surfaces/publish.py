"""Surfaces: write immutable versioned artifacts, then commit SQLite WAL pointer."""

from __future__ import annotations

from datetime import UTC, datetime
from pathlib import Path
from uuid import uuid4

from jinja2 import Environment, FileSystemLoader

from verity.contracts import (
    DataSnapshot,
    JudgmentResult,
    MeasurementResult,
    PublishedRun,
)
from verity.store import Store

_TEMPLATE_DIR = Path(__file__).resolve().parent / "templates"


def _render_signal_card_md(
    *,
    run_id: str,
    measurement: MeasurementResult,
    judgment: JudgmentResult,
) -> str:
    env = Environment(loader=FileSystemLoader(_TEMPLATE_DIR), autoescape=False)
    template = env.get_template("signal_card.md.j2")
    return template.render(run_id=run_id, measurement=measurement, judgment=judgment) + "\n"


def publish(
    *,
    snapshot: DataSnapshot,
    measurement: MeasurementResult,
    judgment: JudgmentResult,
    output_dir: Path,
    store: Store,
) -> PublishedRun:
    """Write immutable artifacts first, then conditionally advance ``current``.

    Diagnostic/fixture/quality-failed runs are written to ``diagnostics/`` and
    never overwrite the ``current`` official pointer.
    """
    now = datetime.now(UTC)
    run_id = f"{snapshot.mode}_{now.strftime('%Y%m%dT%H%M%SZ')}_{uuid4().hex[:6]}"
    promote_official = judgment.official_publish_allowed and snapshot.mode == "official" and measurement.quality_ok

    bucket = "releases" if promote_official else "diagnostics"
    artifact_dir = output_dir / bucket / run_id
    artifact_dir.mkdir(parents=True, exist_ok=True)

    snapshot_file = artifact_dir / "snapshot.json"
    measurement_file = artifact_dir / "measurement.json"
    judgment_file = artifact_dir / "judgment.json"
    card_file = artifact_dir / "signal_card.md"

    snapshot_file.write_text(snapshot.model_dump_json(indent=2), encoding="utf-8")
    measurement_file.write_text(measurement.model_dump_json(indent=2), encoding="utf-8")
    judgment_file.write_text(judgment.model_dump_json(indent=2), encoding="utf-8")
    card_file.write_text(
        _render_signal_card_md(run_id=run_id, measurement=measurement, judgment=judgment),
        encoding="utf-8",
    )

    artifacts = {
        "snapshot": snapshot_file,
        "measurement": measurement_file,
        "judgment": judgment_file,
        "signal_card": card_file,
    }
    pointer_name = "current" if promote_official else None
    store.commit_run(
        run_id=run_id,
        payload={
            "mode": snapshot.mode,
            "quality_ok": measurement.quality_ok,
            "judgment_status": judgment.status,
            "official_publish_allowed": judgment.official_publish_allowed,
            "as_of": measurement.as_of,
            "artifact_dir": str(artifact_dir),
        },
        artifacts=artifacts,
        promote_pointer=pointer_name,
    )

    status = "published_official" if promote_official else "published_diagnostic"
    note = (
        "Committed immutable artifacts and advanced current pointer."
        if promote_official
        else "Stored under diagnostics/; existing current pointer was not modified."
    )
    return PublishedRun(
        run_id=run_id,
        mode=snapshot.mode,
        status=status,  # type: ignore[arg-type]
        pointer_updated=promote_official,
        artifact_dir=artifact_dir,
        artifacts={k: str(v) for k, v in artifacts.items()},
        note=note,
    )
