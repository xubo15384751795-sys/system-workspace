"""Unified business pipeline: collect -> measure -> evaluate -> publish.

Learning / Audit stays strictly outside this flow and never gates execution.
"""

from __future__ import annotations

from dataclasses import dataclass
from datetime import date
from pathlib import Path

from verity.config import Settings
from verity.contracts import (
    DataSnapshot,
    JudgmentResult,
    MeasurementResult,
    PublishedRun,
)
from verity.judgment.evaluate import evaluate
from verity.measurement.measure import measure
from verity.providers.fred import DEFAULT_REQUIRED_SERIES, FredProvider
from verity.providers.snapshot import collect
from verity.store import Store
from verity.surfaces.publish import publish


@dataclass(frozen=True)
class PipelineRun:
    snapshot: DataSnapshot
    measurement: MeasurementResult
    judgment: JudgmentResult
    published: PublishedRun


def run_pipeline(
    settings: Settings,
    *,
    panel_path: Path | None = None,
    fixture: bool = False,
    fred: bool = False,
    fred_series: list[str] | tuple[str, ...] | None = None,
    start_date: str | None = None,
    end_date: str | None = None,
    fred_provider: FredProvider | None = None,
    required_series: tuple[str, ...] | None = None,
    reference_date: date | None = None,
) -> PipelineRun:
    """Run the four main business modules in sequence."""
    data_dir = settings.resolved_data_dir()
    output_dir = settings.resolved_output_dir()
    store = Store(settings.resolved_db_path())

    # 1. Harvester
    snapshot = collect(
        panel_path=panel_path,
        fixture=fixture,
        fred=fred,
        fred_series=fred_series,
        start_date=start_date,
        end_date=end_date,
        fred_provider=fred_provider,
        snapshot_dir=data_dir,
    )

    # 2. Measurement
    effective_required = (
        required_series
        if required_series is not None
        else (DEFAULT_REQUIRED_SERIES if fred else ())
    )
    measurement = measure(
        snapshot,
        required_series=effective_required,
        reference_date=reference_date,
    )

    # 3. Judgment
    judgment = evaluate(measurement)

    # 4. Surfaces
    published = publish(
        snapshot=snapshot,
        measurement=measurement,
        judgment=judgment,
        output_dir=output_dir,
        store=store,
    )

    return PipelineRun(
        snapshot=snapshot,
        measurement=measurement,
        judgment=judgment,
        published=published,
    )
