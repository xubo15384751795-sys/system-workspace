"""Focused W02 tests for FRED provider, snapshot collection, and quality checks."""

from __future__ import annotations

from datetime import date
from pathlib import Path

import httpx
import pandas as pd
import pytest
from verity.config import Settings
from verity.learning.review import review
from verity.pipeline import run_pipeline
from verity.providers.fred import FredProvider, MissingFredApiKeyError
from verity.store import Store


def _mock_fred_transport(calls: list[httpx.Request]) -> httpx.MockTransport:
    def handler(request: httpx.Request) -> httpx.Response:
        calls.append(request)
        if len(calls) == 1:
            return httpx.Response(503, text="temporary outage")
        sid = request.url.params["series_id"]
        if sid == "NFCICREDIT":
            return httpx.Response(
                200,
                json={
                    "units": "index",
                    "realtime_start": "2026-08-21",
                    "realtime_end": "2026-08-21",
                    "observations": [
                        {"date": "2026-08-14", "value": "-0.32"},
                        {"date": "2026-08-21", "value": "."},
                    ],
                },
            )
        return httpx.Response(
            200,
            json={
                "units": "percent",
                "realtime_start": "2026-08-21",
                "realtime_end": "2026-08-21",
                "observations": [
                    {"date": "2026-08-20", "value": "4.33"},
                    {"date": "2026-08-21", "value": "4.35"},
                ],
            },
        )

    return httpx.MockTransport(handler)


def test_fred_provider_requires_api_key(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.delenv("FRED_API_KEY", raising=False)
    with FredProvider(api_key="") as provider, pytest.raises(MissingFredApiKeyError):
        provider.fetch_series("SOFR")


def test_fred_pipeline_retries_preserves_missing_and_does_not_promote(tmp_path: Path) -> None:
    calls: list[httpx.Request] = []
    settings = Settings(workspace_root=tmp_path)
    with FredProvider(
        api_key="test-key",
        throttle_s=0.0,
        transport=_mock_fred_transport(calls),
    ) as provider:
        run = run_pipeline(
            settings,
            fred=True,
            fred_series=("NFCICREDIT", "SOFR"),
            required_series=("NFCICREDIT", "SOFR"),
            start_date="2026-08-01",
            end_date="2026-08-21",
            fred_provider=provider,
            reference_date=date(2026, 8, 24),  # Monday after Friday 2026-08-21
        )

    # First call got 503 and retried cleanly; date range params forwarded.
    assert len(calls) == 3
    assert calls[0].url.params["observation_start"] == "2026-08-01"
    assert calls[0].url.params["observation_end"] == "2026-08-21"

    # Snapshot saved as readable Parquet without forward-filling the missing '.'.
    raw_df = pd.read_parquet(run.snapshot.panel_path)
    assert len(raw_df) == 4
    nfci_missing = raw_df.loc[
        (raw_df["series_id"] == "NFCICREDIT") & (raw_df["date"] == pd.Timestamp("2026-08-21")),
        "value",
    ]
    assert nfci_missing.isna().all()
    assert run.snapshot.vintage_date == "2026-08-21"

    # Weekend / weekly release lag (2026-08-14 -> 2026-08-24 = 6 bd <= 10) stays fresh.
    assert run.measurement.quality_ok is True
    qr = run.measurement.neutral_pressure["quality_report"]
    assert qr["series"]["NFCICREDIT"]["missing_values"] == 1
    assert qr["series"]["NFCICREDIT"]["freshness"] == "fresh"
    assert qr["series"]["SOFR"]["freshness"] == "fresh"

    # Incomplete models must never promote to current pointer.
    assert run.measurement.neutral_pressure_status == "not_implemented"
    assert run.measurement.hmm_regime_status == "not_implemented"
    assert run.judgment.official_publish_allowed is False
    assert run.published.status == "published_diagnostic"
    assert run.published.pointer_updated is False
    assert Store(settings.resolved_db_path()).get_pointer("current") is None


def test_measurement_flags_duplicates_missing_required_and_stale(tmp_path: Path) -> None:
    settings = Settings(workspace_root=tmp_path)
    bad_panel = tmp_path / "quality_issues.parquet"
    pd.DataFrame(
        [
            {"date": "2026-08-03", "series_id": "SOFR", "value": 4.30, "frequency": "daily"},
            {"date": "2026-08-03", "series_id": "SOFR", "value": 4.31, "frequency": "daily"},
        ]
    ).to_parquet(bad_panel, index=False)

    run = run_pipeline(
        settings,
        panel_path=bad_panel,
        required_series=("SOFR", "IORB"),
        reference_date=date(2026, 8, 24),
    )

    assert run.measurement.quality_ok is False
    joined = " | ".join(run.measurement.quality_issues)
    assert "duplicate" in joined
    assert "missing required series: IORB" in joined
    assert "stale" in joined
    assert run.judgment.status == "blocked_quality"
    assert run.published.pointer_updated is False
    assert review(Store(settings.resolved_db_path())).diagnostic_runs == 1


def test_fixture_run_is_isolated(tmp_path: Path) -> None:
    settings = Settings(workspace_root=tmp_path)
    run = run_pipeline(settings, fixture=True)
    assert run.snapshot.mode == "fixture"
    assert run.judgment.status == "blocked_fixture"
    assert run.published.pointer_updated is False
    assert Store(settings.resolved_db_path()).get_pointer("current") is None
