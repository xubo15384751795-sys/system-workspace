"""Minimal business contracts for Verity v2."""

from __future__ import annotations

from datetime import datetime
from pathlib import Path
from typing import Any, Literal

from pydantic import BaseModel, Field

RunMode = Literal["official", "fixture"]
ModelStatus = Literal["computed", "unavailable", "not_implemented"]


class DataSnapshot(BaseModel):
    """Output of Harvester.collect()."""

    snapshot_id: str
    source: str
    mode: RunMode
    as_of: str | None = None
    captured_at: datetime
    panel_path: Path
    row_count: int
    series_count: int
    series_ids: list[str] = Field(default_factory=list)
    date_min: str | None = None
    date_max: str | None = None
    vintage_date: str | None = None
    sha256: str


class MeasurementResult(BaseModel):
    """Output of Measurement.measure()."""

    snapshot_id: str
    mode: RunMode
    quality_ok: bool
    quality_issues: list[str] = Field(default_factory=list)
    as_of: str | None = None
    neutral_pressure_status: ModelStatus = "unavailable"
    neutral_pressure: dict[str, Any] = Field(default_factory=dict)
    hmm_regime_status: ModelStatus = "not_implemented"
    hmm_regime: dict[str, Any] = Field(default_factory=dict)


class JudgmentResult(BaseModel):
    """Output of Judgment.evaluate()."""

    snapshot_id: str
    mode: RunMode
    status: Literal["draft", "blocked_quality", "blocked_fixture"]
    official_publish_allowed: bool
    stance: str = "not_implemented"
    risk_mapping_status: ModelStatus = "not_implemented"
    summary: str
    reasons: list[str] = Field(default_factory=list)


class PublishedRun(BaseModel):
    """Output of Surfaces.publish()."""

    run_id: str
    mode: RunMode
    status: Literal["published_official", "published_diagnostic", "skipped_not_promoted"]
    pointer_updated: bool
    artifact_dir: Path
    artifacts: dict[str, str] = Field(default_factory=dict)
    note: str = ""


class ReviewResult(BaseModel):
    """Output of Learning.review() (sidecar only; never gates the main line)."""

    reviewed_at: datetime
    current_run_id: str | None = None
    total_runs: int = 0
    official_runs: int = 0
    diagnostic_runs: int = 0
    notes: list[str] = Field(default_factory=list)
