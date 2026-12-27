"""Measurement: Pandera schema + data quality + frequency-aware freshness checks.

In W02, neutral pressure and HMM regime math migration is intentionally deferred;
both remain explicitly labeled ``not_implemented`` unless separately requested.
"""

from __future__ import annotations

from datetime import date
from typing import Any

import pandas as pd
import pandera.pandas as pa

from verity.contracts import DataSnapshot, MeasurementResult
from verity.providers.fred import FREQUENCY_BY_SERIES

PANEL_SCHEMA = pa.DataFrameSchema(
    {
        "date": pa.Column(nullable=False),
        "series_id": pa.Column(str, nullable=False),
        "value": pa.Column(nullable=True),
    },
    strict=False,
)

# Business-day staleness limits distinguishing normal weekends / release lags
# from genuine missing or stale data.
MAX_BUSINESS_DAY_LAG: dict[str, int] = {
    "daily": 3,
    "weekly": 10,
    "monthly": 35,
}


def _business_days_between(start: date, end: date) -> int:
    if start >= end:
        return 0
    return max(0, len(pd.bdate_range(start, end)) - 1)


def _infer_frequency(series_df: pd.DataFrame, series_id: str) -> str:
    if "frequency" in series_df.columns:
        vals = series_df["frequency"].dropna().astype(str).str.lower()
        if not vals.empty:
            freq = vals.mode().iloc[0]
            if freq in MAX_BUSINESS_DAY_LAG:
                return freq
    bare_id = series_id.split(":", 1)[-1]
    return FREQUENCY_BY_SERIES.get(series_id) or FREQUENCY_BY_SERIES.get(bare_id, "daily")


def _series_quality_report(
    panel: pd.DataFrame,
    *,
    reference_date: date,
    required_series: tuple[str, ...] = (),
) -> tuple[dict[str, Any], list[str]]:
    issues: list[str] = []
    df = panel.copy()
    df["date"] = pd.to_datetime(df["date"], utc=True, errors="coerce").dt.tz_convert(None)
    df["value_num"] = pd.to_numeric(df["value"], errors="coerce")

    bad_dates = int(df["date"].isna().sum())
    if bad_dates:
        issues.append(f"unparseable dates: {bad_dates}")

    dup_mask = df.dropna(subset=["date"]).duplicated(subset=["series_id", "date"], keep=False)
    duplicate_rows = int(dup_mask.sum())
    if duplicate_rows:
        issues.append(f"duplicate (series_id, date) observations: {duplicate_rows}")

    present_ids = set(df["series_id"].dropna().astype(str).unique())
    missing_required = [sid for sid in required_series if sid not in present_ids]
    if missing_required:
        issues.append(f"missing required series: {', '.join(missing_required)}")

    per_series: dict[str, Any] = {}
    for sid in sorted(present_ids):
        sub = df[df["series_id"] == sid].dropna(subset=["date"])
        total = len(sub)
        missing_vals = int(sub["value_num"].isna().sum())
        usable = sub[sub["value_num"].notna()]
        latest_date = usable["date"].max().date() if not usable.empty else None
        freq = _infer_frequency(sub, sid)
        max_lag = MAX_BUSINESS_DAY_LAG.get(freq, 5)
        lag_bd = _business_days_between(latest_date, reference_date) if latest_date else None

        if latest_date is None:
            freshness = "empty"
            issues.append(f"{sid}: no valid numeric observations")
        elif lag_bd is not None and lag_bd > max_lag:
            freshness = "stale"
            issues.append(f"{sid}: stale ({lag_bd} business days > {max_lag} for {freq}, latest={latest_date})")
        else:
            freshness = "fresh"

        per_series[sid] = {
            "frequency": freq,
            "rows": total,
            "missing_values": missing_vals,
            "latest_date": str(latest_date) if latest_date else None,
            "business_day_lag": lag_bd,
            "max_business_day_lag": max_lag,
            "freshness": freshness,
        }

    return {
        "reference_date": str(reference_date),
        "duplicate_observations": duplicate_rows,
        "missing_required_series": missing_required,
        "series": per_series,
    }, issues


def measure(
    snapshot: DataSnapshot,
    *,
    required_series: tuple[str, ...] = (),
    reference_date: date | None = None,
) -> MeasurementResult:
    """Validate snapshot schema, duplicates, missing values, required series, and freshness."""
    issues: list[str] = []
    try:
        panel = pd.read_parquet(snapshot.panel_path)
    except Exception as exc:  # noqa: BLE001 — surfaced as quality issue
        return MeasurementResult(
            snapshot_id=snapshot.snapshot_id,
            mode=snapshot.mode,
            quality_ok=False,
            quality_issues=[f"failed to read parquet: {type(exc).__name__}: {exc}"],
            as_of=snapshot.as_of,
            neutral_pressure_status="not_implemented",
            hmm_regime_status="not_implemented",
        )

    if panel.empty:
        return MeasurementResult(
            snapshot_id=snapshot.snapshot_id,
            mode=snapshot.mode,
            quality_ok=False,
            quality_issues=["panel has zero rows"],
            as_of=snapshot.as_of,
            neutral_pressure_status="not_implemented",
            hmm_regime_status="not_implemented",
        )

    try:
        PANEL_SCHEMA.validate(panel, lazy=True)
    except pa.errors.SchemaErrors as exc:
        issues.append(f"schema validation failed: {len(exc.failure_cases)} error(s)")
        return MeasurementResult(
            snapshot_id=snapshot.snapshot_id,
            mode=snapshot.mode,
            quality_ok=False,
            quality_issues=issues,
            as_of=snapshot.as_of,
            neutral_pressure_status="not_implemented",
            hmm_regime_status="not_implemented",
        )

    ref_date = reference_date or (
        date.fromisoformat(snapshot.as_of) if snapshot.as_of else date.today()
    )
    quality_report, quality_issues = _series_quality_report(
        panel,
        reference_date=ref_date,
        required_series=required_series,
    )
    issues.extend(quality_issues)

    return MeasurementResult(
        snapshot_id=snapshot.snapshot_id,
        mode=snapshot.mode,
        quality_ok=not issues,
        quality_issues=issues,
        as_of=snapshot.as_of,
        neutral_pressure_status="not_implemented",
        neutral_pressure={
            "reason": "W02 focuses on data acquisition and quality checks",
            "quality_report": quality_report,
        },
        hmm_regime_status="not_implemented",
        hmm_regime={"reason": "W02 leaves HMM regime migration deferred"},
    )
