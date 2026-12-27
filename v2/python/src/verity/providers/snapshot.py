"""Harvester: build raw Parquet DataSnapshots from FRED, a local panel, or a fixture."""

from __future__ import annotations

import hashlib
from datetime import UTC, datetime
from pathlib import Path
from uuid import uuid4

import pandas as pd

from verity.contracts import DataSnapshot
from verity.providers.fred import DEFAULT_FRED_SERIES, FredProvider


def _file_sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def _date_bounds(df: pd.DataFrame) -> tuple[str | None, str | None]:
    if "date" not in df.columns or df.empty:
        return None, None
    dates = pd.to_datetime(df["date"], errors="coerce").dropna()
    if dates.empty:
        return None, None
    return str(dates.min().date()), str(dates.max().date())


def _series_ids(df: pd.DataFrame) -> list[str]:
    if "series_id" not in df.columns or df.empty:
        return []
    return sorted(str(x) for x in df["series_id"].dropna().unique())


def _latest_vintage(df: pd.DataFrame) -> str | None:
    if "vintage_date" not in df.columns or df.empty:
        return None
    vintages = df["vintage_date"].dropna().astype(str)
    vintages = vintages[vintages.str.len() > 0]
    return str(vintages.max()) if not vintages.empty else None


def collect(
    *,
    panel_path: Path | None = None,
    fixture: bool = False,
    fred: bool = False,
    fred_series: list[str] | tuple[str, ...] | None = None,
    start_date: str | None = None,
    end_date: str | None = None,
    fred_provider: FredProvider | None = None,
    snapshot_dir: Path | None = None,
) -> DataSnapshot:
    """Create a raw DataSnapshot from exactly one source mode.

    No unconditional forward-filling is performed in Harvester; raw series
    frequencies and missing observations are preserved in the Parquet snapshot.
    """
    modes = sum([panel_path is not None, fixture, fred])
    if modes != 1:
        raise ValueError("Specify exactly one of panel_path, fixture=True, or fred=True")

    now = datetime.now(UTC)
    snapshot_id = f"snap_{now.strftime('%Y%m%dT%H%M%SZ')}_{uuid4().hex[:6]}"

    if fixture:
        if snapshot_dir is None:
            raise ValueError("snapshot_dir is required when fixture=True")
        out_dir = snapshot_dir / "fixtures"
        out_dir.mkdir(parents=True, exist_ok=True)
        target = out_dir / f"{snapshot_id}.parquet"
        df = pd.DataFrame(
            [
                {
                    "date": pd.Timestamp("2026-08-20"),
                    "series_id": "FIXTURE:A",
                    "value": 1.0,
                    "source_id": "fixture",
                    "frequency": "daily",
                    "vintage_date": "2026-08-20",
                    "captured_at": now.isoformat(),
                },
                {
                    "date": pd.Timestamp("2026-08-21"),
                    "series_id": "FIXTURE:A",
                    "value": 1.5,
                    "source_id": "fixture",
                    "frequency": "daily",
                    "vintage_date": "2026-08-21",
                    "captured_at": now.isoformat(),
                },
            ]
        )
        df.to_parquet(target, index=False)
        dmin, dmax = _date_bounds(df)
        return DataSnapshot(
            snapshot_id=snapshot_id,
            source="explicit_test_fixture",
            mode="fixture",
            as_of=dmax,
            captured_at=now,
            panel_path=target,
            row_count=len(df),
            series_count=len(_series_ids(df)),
            series_ids=_series_ids(df),
            date_min=dmin,
            date_max=dmax,
            vintage_date=_latest_vintage(df),
            sha256=_file_sha256(target),
        )

    if fred:
        if snapshot_dir is None:
            raise ValueError("snapshot_dir is required when fred=True")
        series_list = tuple(fred_series) if fred_series else tuple(s.series_id for s in DEFAULT_FRED_SERIES)
        owns_provider = fred_provider is None
        provider = fred_provider or FredProvider()
        try:
            df = provider.fetch_many(series_list, start_date=start_date, end_date=end_date)
        finally:
            if owns_provider:
                provider.close()

        out_dir = snapshot_dir / "raw" / "fred"
        out_dir.mkdir(parents=True, exist_ok=True)
        target = out_dir / f"{snapshot_id}.parquet"
        df.to_parquet(target, index=False)
        dmin, dmax = _date_bounds(df)
        sids = _series_ids(df)
        return DataSnapshot(
            snapshot_id=snapshot_id,
            source="fred_api",
            mode="official",
            as_of=dmax,
            captured_at=now,
            panel_path=target,
            row_count=len(df),
            series_count=len(sids),
            series_ids=sids,
            date_min=dmin,
            date_max=dmax,
            vintage_date=_latest_vintage(df),
            sha256=_file_sha256(target),
        )

    assert panel_path is not None
    if not panel_path.is_file():
        raise FileNotFoundError(f"Panel file not found: {panel_path}")

    df = pd.read_parquet(panel_path)
    dmin, dmax = _date_bounds(df)
    sids = _series_ids(df)
    return DataSnapshot(
        snapshot_id=snapshot_id,
        source=str(panel_path),
        mode="official",
        as_of=dmax,
        captured_at=now,
        panel_path=panel_path,
        row_count=len(df),
        series_count=len(sids),
        series_ids=sids,
        date_min=dmin,
        date_max=dmax,
        vintage_date=_latest_vintage(df),
        sha256=_file_sha256(panel_path),
    )
