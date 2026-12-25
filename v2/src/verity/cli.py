"""Minimal CLI entrypoint for Verity v2."""

from __future__ import annotations

import argparse
import json

from verity import __version__
from verity.config import Settings
from verity.store import Store


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(prog="verity", description="Verity v2 macro-risk pipeline")
    parser.add_argument("--version", action="version", version=f"verity {__version__}")
    sub = parser.add_subparsers(dest="command", required=True)
    sub.add_parser("check", help="Print resolved config and current committed pointer")
    sub.add_parser("run", help="Run the pipeline (not yet wired to migrated steps)")

    args = parser.parse_args(argv)
    settings = Settings()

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
        print(json.dumps({"status": "not_implemented", "message": "Migrate core steps first"}))
        return 0

    return 1


if __name__ == "__main__":
    raise SystemExit(main())
