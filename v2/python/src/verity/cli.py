"""Minimal CLI entrypoint for Verity v2."""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

from verity import __version__
from verity.config import Settings
from verity.learning.review import review
from verity.pipeline import run_pipeline
from verity.providers.fred import MissingFredApiKeyError
from verity.store import Store


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(prog="verity", description="Verity v2 macro-risk pipeline")
    parser.add_argument("--version", action="version", version=f"verity {__version__}")
    sub = parser.add_subparsers(dest="command", required=True)

    sub.add_parser("check", help="Print resolved config and current committed pointer")

    run_parser = sub.add_parser("run", help="Run collect -> measure -> evaluate -> publish")
    source = run_parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--panel", type=Path, help="Read-only Parquet panel path")
    source.add_argument("--fixture", action="store_true", help="Run explicit test fixture")
    source.add_argument("--fred", action="store_true", help="Fetch raw series from official FRED API")
    run_parser.add_argument("--series", nargs="+", help="Optional explicit FRED series IDs")
    run_parser.add_argument("--start-date", default="2020-01-01", help="FRED observation_start (YYYY-MM-DD)")
    run_parser.add_argument("--end-date", default=None, help="FRED observation_end (YYYY-MM-DD)")

    sub.add_parser("review", help="Run sidecar read-only review over stored runs")

    args = parser.parse_args(argv)
    settings = Settings.from_env()

    if args.command == "check":
        store = Store(settings.resolved_db_path())
        payload = {
            "version": __version__,
            "data_dir": str(settings.resolved_data_dir()),
            "output_dir": str(settings.resolved_output_dir()),
            "db_path": str(settings.resolved_db_path()),
            "current": store.get_pointer("current"),
        }
        print(json.dumps(payload, indent=2))
        return 0

    if args.command == "run":
        try:
            result = run_pipeline(
                settings,
                panel_path=args.panel,
                fixture=args.fixture,
                fred=args.fred,
                fred_series=args.series,
                start_date=args.start_date if args.fred else None,
                end_date=args.end_date if args.fred else None,
            )
        except MissingFredApiKeyError as exc:
            print(f"ERROR: {exc}", file=sys.stderr)
            return 2

        payload = {
            "snapshot_id": result.snapshot.snapshot_id,
            "source": result.snapshot.source,
            "mode": result.snapshot.mode,
            "row_count": result.snapshot.row_count,
            "series_count": result.snapshot.series_count,
            "date_min": result.snapshot.date_min,
            "date_max": result.snapshot.date_max,
            "quality_ok": result.measurement.quality_ok,
            "quality_issues": result.measurement.quality_issues,
            "neutral_pressure_status": result.measurement.neutral_pressure_status,
            "hmm_regime_status": result.measurement.hmm_regime_status,
            "judgment_status": result.judgment.status,
            "official_publish_allowed": result.judgment.official_publish_allowed,
            "risk_mapping_status": result.judgment.risk_mapping_status,
            "published_status": result.published.status,
            "pointer_updated": result.published.pointer_updated,
            "artifact_dir": str(result.published.artifact_dir),
        }
        print(json.dumps(payload, indent=2))
        return 0

    if args.command == "review":
        store = Store(settings.resolved_db_path())
        print(review(store).model_dump_json(indent=2))
        return 0

    return 1


if __name__ == "__main__":
    raise SystemExit(main())
