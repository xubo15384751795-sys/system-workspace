"""Smoke tests for Verity v2 core infrastructure."""

from __future__ import annotations

import json
from pathlib import Path

from verity.cli import main
from verity.config import Settings
from verity.pipeline import Step, run_dag
from verity.store import Store


def test_settings_defaults(tmp_path: Path) -> None:
    s = Settings(workspace_root=tmp_path)
    assert s.resolved_data_dir() == tmp_path / "var" / "data"
    assert s.resolved_output_dir() == tmp_path / "var" / "output"
    assert s.resolved_db_path() == tmp_path / "var" / "data" / "verity.db"


def test_store_commit_and_pointer(tmp_path: Path) -> None:
    artifact = tmp_path / "signal.json"
    artifact.write_text('{"ok": true}', encoding="utf-8")

    store = Store(tmp_path / "verity.db")
    assert store.get_pointer("current") is None

    store.commit_run(
        run_id="run-001",
        payload={"stance": "WATCH"},
        artifacts={"signal": artifact},
    )
    ptr = store.get_pointer("current")
    assert ptr is not None
    assert ptr["run_id"] == "run-001"
    assert ptr["status"] == "committed"
    assert ptr["payload"] == {"stance": "WATCH"}


def test_pipeline_topological_order_and_blocking() -> None:
    seen: list[str] = []

    def ok(name: str):
        def _fn(ctx: dict) -> str:
            seen.append(name)
            return name

        return _fn

    def boom(_ctx: dict) -> None:
        seen.append("fail")
        raise RuntimeError("broken provider")

    results = run_dag(
        [
            Step("downstream", ok("downstream"), depends_on=("fail",)),
            Step("soft", ok("soft"), depends_on=("ok_root",)),
            Step("fail", boom, depends_on=("ok_root",), blocking=True),
            Step("ok_root", ok("ok_root")),
        ]
    )
    by_name = {r.name: r for r in results}
    assert seen[0] == "ok_root"
    assert by_name["ok_root"].status == "ok"
    assert by_name["soft"].status == "ok"
    assert by_name["fail"].status == "failed"
    assert by_name["downstream"].status == "blocked"
    assert by_name["downstream"].blocked_by == ["fail"]


def test_cli_check(tmp_path: Path, monkeypatch, capsys) -> None:
    monkeypatch.setenv("VERITY_WORKSPACE_ROOT", str(tmp_path))
    assert main(["check"]) == 0
    payload = json.loads(capsys.readouterr().out)
    assert payload["version"] == "0.1.0"
    assert payload["current"] is None
