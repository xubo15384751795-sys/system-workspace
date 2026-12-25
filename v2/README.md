# Verity v2

English | [简体中文](README.zh-CN.md)

Clean single-package rebuild of Verity's macro-risk pipeline, incubated inside
`v2/` so agents can inspect legacy code and `Data/` in one workspace without
importing any legacy module.

When ready to split into its own repository:

```bash
git subtree split --prefix=v2 -b v2-main
# or simply move v2/ out and run `git init`
```

## Architecture

```mermaid
flowchart LR
  P["providers/\nFRED · Tiingo · H.4.1\nETF · OpenBB · SEC"] --> S["store.py\nSQLite WAL + Parquet"]
  P --> M["measurement/\nNeutral Pressure · Freshness\n(Pandera + DuckDB)"]
  M --> J["judgment/\nSynthesis · Promotion Gate\nRisk Sizing"]
  J --> U["surfaces/\nSignal Card · Brief\n(Jinja2 + Pydantic)"]
  U --> S
  H["http.py\nhttpx + tenacity"] -.-> P
  C["config.py\npydantic-settings"] -.-> P & M & J & U
  D["pipeline.py\ngraphlib.TopologicalSorter"] -.-> P & M & J & U
```

## Quick Test

From the repo root using the existing Python 3.13 environment (note: `v2` should
eventually use its own `uv venv` because the legacy `.venv` has an editable install
named `verity`):

```bash
.venv/bin/python -m pytest -c v2/pyproject.toml v2/tests -q
.venv/bin/python -c "import sys; sys.path.insert(0, 'v2/src'); from verity.cli import main; raise SystemExit(main(['check']))"
```

## Legacy → `v2/` Migration Map

### Replace with mature libraries (do NOT copy)

| Legacy code | Legacy size | Replaced by in `v2/` |
|---|---:|---|
| `system_runtime/external_http.py`, `harvester/http_gateway.py`, `workbench/external_http.py` | 1,274 L | `verity/http.py` (`httpx` + `tenacity`) |
| `system_runtime/{pipeline,plan_apply,schedule_slots}.py`, `orchestration/{pipeline_dag,runner,sequence_executor,run_parity}.py` | 4,572 L | `verity/pipeline.py` (`graphlib.TopologicalSorter`) + cron/systemd (or Dagster if needed) |
| `system_runtime/{publish_transaction,publish_admission}.py`, `verity/runtime/{run_bundle,_current_publish,runtime_io}.py`, `harvester/release.py`, `workbench/workspace/promote_snapshot.py` | 4,819 L | `verity/store.py` (SQLite WAL transactions + immutable Parquet) |
| `system_runtime/{observability,events,daily_heartbeat,minimum_monitoring}.py`, `verity/runtime/{_notify,_daily_observability,daily_monitoring}.py` | 2,088 L | `structlog` + `apprise` (optional) |
| `system_runtime/canonical_ids.py`, `verity/runtime/{_authority_graph,_incentive_engine,_governance_freeze}.py` | 2,284 L | Dropped (keep simple UUID/SHA-256 helpers where needed) |
| `scripts/` (134 shims), `governance/` (57 files), `packages/learning_hub/` | ~12k+ L | Dropped from default path (optional sidecar later) |

### Core business files worth migrating into `v2/`

| Legacy file | LOC | Target in `v2/` | Notes |
|---|---:|---|---|
| `packages/harvester/src/harvester/providers/{base,fred,treasury,cboe_direct,sec,h41,openbb_provider,etf_market_data,etf_yfinance,external_indicators}.py` | 4,462 | `src/verity/providers/` | Swap HTTP calls to `verity.http.HttpClient`; keep source IDs |
| `packages/harvester/src/harvester/core/{source_spec,observation,provenance,availability}.py` | 850 | `src/verity/models.py` | Rewrite dict schemas as Pydantic v2 models |
| `packages/workbench/src/workbench/measurement/{neutral_pressure_measurement,public_residual_stress,stability_diagnostics,shadow_mass_model,professional_methods}.py` | 2,767 | `src/verity/measurement/` | Core calculations only; drop workspace path guessing |
| `packages/workbench/src/workbench/measurement/{freshness_validator,quality_field_validator}.py` | 1,179 | `src/verity/measurement/quality.py` | Simplify with `pandera` checks |
| `packages/workbench/src/ml/{regime_detector,confidence_calibration}.py` | 906 | `src/verity/measurement/regime.py` | Optional `ml` extra (`hmmlearn` / `scikit-learn`) |
| `packages/workbench/src/workbench/judgment/{layer,synthesizer,neutral_state,promotion_gate,trade_decision_layer,trade_risk_gate}.py` | 2,801 | `src/verity/judgment/` | Pure functions taking Pydantic/DataFrame inputs |
| `packages/workbench/src/workbench/surfaces/{build_signal_card,build_work_brief,build_current_status,build_next_actions,build_data_gaps,signal_consensus}.py` | 3,485 | `src/verity/surfaces/` | Replace string concat with Jinja2 templates + Pydantic models |
