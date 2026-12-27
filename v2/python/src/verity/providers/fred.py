"""Minimal official FRED REST API provider built on httpx + tenacity."""

from __future__ import annotations

import os
import time
from dataclasses import dataclass
from datetime import UTC, datetime
from typing import Any, Self

import httpx
import pandas as pd
from tenacity import (
    retry,
    retry_if_exception_type,
    stop_after_attempt,
    wait_exponential,
)

FRED_OBSERVATIONS_URL = "https://api.stlouisfed.org/fred/series/observations"
_RETRYABLE_STATUS_CODES = {429, 500, 502, 503, 504}


@dataclass(frozen=True)
class SeriesSpec:
    series_id: str
    frequency: str  # "daily" | "weekly"
    role: str


# Core FRED series required by neutral pressure (M + D FRED components)
# and key macro context for future HMM regime work.
DEFAULT_FRED_SERIES: tuple[SeriesSpec, ...] = (
    SeriesSpec("NFCICREDIT", "weekly", "neutral_pressure_M"),
    SeriesSpec("NFCIRISK", "weekly", "neutral_pressure_D"),
    SeriesSpec("DCPF3M", "daily", "derived:CP_TBILL_SPREAD"),
    SeriesSpec("DGS3MO", "daily", "derived:CP_TBILL_SPREAD"),
    SeriesSpec("SOFR", "daily", "derived:SOFR_IORB_SPREAD"),
    SeriesSpec("IORB", "daily", "derived:SOFR_IORB_SPREAD"),
    SeriesSpec("VIXCLS", "daily", "hmm_context"),
    SeriesSpec("BAMLH0A0HYM2", "daily", "hmm_context"),
    SeriesSpec("T10Y2Y", "daily", "hmm_context"),
)

DEFAULT_REQUIRED_SERIES: tuple[str, ...] = tuple(
    spec.series_id for spec in DEFAULT_FRED_SERIES[:6]
)

FREQUENCY_BY_SERIES: dict[str, str] = {
    spec.series_id: spec.frequency for spec in DEFAULT_FRED_SERIES
}


class MissingFredApiKeyError(RuntimeError):
    """Raised when FRED_API_KEY is not configured in the environment."""


class FredProvider:
    """Fetch raw observations from the official FRED REST API."""

    source_id = "fred"

    def __init__(
        self,
        *,
        api_key: str | None = None,
        timeout_s: float = 30.0,
        max_attempts: int = 3,
        throttle_s: float = 0.25,
        transport: httpx.BaseTransport | None = None,
    ) -> None:
        self._api_key = (api_key if api_key is not None else os.environ.get("FRED_API_KEY", "")).strip()
        self._timeout_s = timeout_s
        self._max_attempts = max_attempts
        self._throttle_s = throttle_s
        self._client = httpx.Client(
            timeout=timeout_s,
            headers={"User-Agent": "Verity-v2/0.1.0"},
            transport=transport,
        )

    def close(self) -> None:
        self._client.close()

    def __enter__(self) -> Self:
        return self

    def __exit__(self, *_: object) -> None:
        self.close()

    def _get_json(self, params: dict[str, Any]) -> dict[str, Any]:
        @retry(
            stop=stop_after_attempt(self._max_attempts),
            wait=wait_exponential(multiplier=0.5, min=0.5, max=8.0),
            retry=retry_if_exception_type((httpx.TransportError, httpx.HTTPStatusError)),
            reraise=True,
        )
        def _request() -> dict[str, Any]:
            resp = self._client.get(FRED_OBSERVATIONS_URL, params=params)
            if resp.status_code in _RETRYABLE_STATUS_CODES:
                resp.raise_for_status()
            resp.raise_for_status()
            payload = resp.json()
            if not isinstance(payload, dict):
                raise TypeError("FRED response is not a JSON object")
            return payload

        return _request()

    def fetch_series(
        self,
        series_id: str,
        *,
        start_date: str | None = None,
        end_date: str | None = None,
        frequency: str | None = None,
    ) -> pd.DataFrame:
        """Fetch one FRED series without forward-filling missing observations."""
        if not self._api_key:
            raise MissingFredApiKeyError(
                "FRED_API_KEY is not set in the environment. "
                "Export FRED_API_KEY to fetch live observations from api.stlouisfed.org."
            )

        params: dict[str, Any] = {
            "series_id": series_id,
            "api_key": self._api_key,
            "file_type": "json",
            "sort_order": "asc",
        }
        if start_date:
            params["observation_start"] = start_date
        if end_date:
            params["observation_end"] = end_date

        data = self._get_json(params)
        captured_at = datetime.now(UTC).isoformat()
        observations = data.get("observations") or []
        freq = frequency or FREQUENCY_BY_SERIES.get(series_id, "unknown")
        unit = str(data.get("units") or "")
        vintage_date = data.get("realtime_end") or data.get("realtime_start")

        rows: list[dict[str, Any]] = []
        for obs in observations:
            obs_date = obs.get("date")
            if not obs_date:
                continue
            raw_val = obs.get("value")
            if raw_val in (None, "", "."):
                value: float | None = None
            else:
                try:
                    value = float(raw_val)
                except (TypeError, ValueError):
                    value = None
            rows.append(
                {
                    "date": obs_date,
                    "series_id": series_id,
                    "value": value,
                    "unit": unit,
                    "frequency": freq,
                    "source_id": self.source_id,
                    "vintage_date": obs.get("realtime_start") or vintage_date,
                    "captured_at": captured_at,
                }
            )

        if not rows:
            return pd.DataFrame(
                columns=[
                    "date",
                    "series_id",
                    "value",
                    "unit",
                    "frequency",
                    "source_id",
                    "vintage_date",
                    "captured_at",
                ]
            )

        df = pd.DataFrame(rows)
        df["date"] = pd.to_datetime(df["date"])
        df["value"] = pd.to_numeric(df["value"], errors="coerce")
        return df

    def fetch_many(
        self,
        series_ids: list[str] | tuple[str, ...],
        *,
        start_date: str | None = None,
        end_date: str | None = None,
    ) -> pd.DataFrame:
        """Fetch multiple FRED series into one long raw observation DataFrame."""
        if not self._api_key:
            raise MissingFredApiKeyError(
                "FRED_API_KEY is not set in the environment. "
                "Export FRED_API_KEY to fetch live observations from api.stlouisfed.org."
            )

        frames: list[pd.DataFrame] = []
        for idx, sid in enumerate(series_ids):
            frames.append(
                self.fetch_series(sid, start_date=start_date, end_date=end_date)
            )
            if self._throttle_s > 0 and idx < len(series_ids) - 1:
                time.sleep(self._throttle_s)

        if not frames:
            return pd.DataFrame(
                columns=[
                    "date",
                    "series_id",
                    "value",
                    "unit",
                    "frequency",
                    "source_id",
                    "vintage_date",
                    "captured_at",
                ]
            )
        return pd.concat(frames, ignore_index=True)
