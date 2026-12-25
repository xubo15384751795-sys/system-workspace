# Verity v2

[English](README.md) | 简体中文

Verity 宏观风险数据管道与研判引擎的极简单包重构版。当前先在 `v2/` 子目录下孵化，方便 Agent 在同一个工作区里对照老代码与 `Data/`，同时保证**零老仓依赖**（不 import 任何旧模块）。

等 `v2/` 独立跑通后，随时可以拆成独立仓库：

```bash
git subtree split --prefix=v2 -b v2-main
# 或者直接将 v2/ 移出并执行 git init
```

## 架构流程

```mermaid
flowchart LR
  P["providers/\nFRED · Tiingo · H.4.1\nETF · OpenBB · SEC"] --> S["store.py\nSQLite WAL + Parquet"]
  P --> M["measurement/\n中性压力 · 新鲜度\n(Pandera + DuckDB)"]
  M --> J["judgment/\n判断合成 · 晋升门禁\n风险仓位"]
  J --> U["surfaces/\n信号卡 · 简报\n(Jinja2 + Pydantic)"]
  U --> S
  H["http.py\nhttpx + tenacity"] -.-> P
  C["config.py\npydantic-settings"] -.-> P & M & J & U
  D["pipeline.py\ngraphlib.TopologicalSorter"] -.-> P & M & J & U
```

## 快速验证

在仓库根目录使用现有 Python 3.13 环境验证（注意：老 `.venv` 中装有同名 editable 包 `verity`，后续建议给 `v2/` 建独立 `uv venv`）：

```bash
.venv/bin/python -m pytest -c v2/pyproject.toml v2/tests -q
.venv/bin/python -c "import sys; sys.path.insert(0, 'v2/src'); from verity.cli import main; raise SystemExit(main(['check']))"
```

## 老仓 → `v2/` 迁移对照表

### 用成熟库替代（不要照搬旧代码）

| 老仓代码 | 原规模 | `v2/` 替代方案 |
|---|---:|---|
| `system_runtime/external_http.py`、`harvester/http_gateway.py`、`workbench/external_http.py` | 1,274 行 | `verity/http.py`（`httpx` + `tenacity`） |
| `system_runtime/{pipeline,plan_apply,schedule_slots}.py`、`orchestration/{pipeline_dag,runner,sequence_executor,run_parity}.py` | 4,572 行 | `verity/pipeline.py`（标准库 `graphlib.TopologicalSorter`）+ cron/systemd（或按需交给 Dagster） |
| `system_runtime/{publish_transaction,publish_admission}.py`、`verity/runtime/{run_bundle,_current_publish,runtime_io}.py`、`harvester/release.py`、`workbench/workspace/promote_snapshot.py` | 4,819 行 | `verity/store.py`（`SQLite WAL` 事务 + 不可变 Parquet） |
| `system_runtime/{observability,events,daily_heartbeat,minimum_monitoring}.py`、`verity/runtime/{_notify,_daily_observability,daily_monitoring}.py` | 2,088 行 | `structlog` + `apprise`（可选） |
| `system_runtime/canonical_ids.py`、`verity/runtime/{_authority_graph,_incentive_engine,_governance_freeze}.py` | 2,284 行 | 砍掉（按需保留极简 UUID/SHA-256 辅助函数） |
| `scripts/`（134 个 shim）、`governance/`（57 个文件）、`packages/learning_hub/` | ~12k+ 行 | 移出默认主链（以后按需作为旁路工具） |

### 值得迁入 `v2/` 的核心业务文件

| 老仓文件 | 行数 | 目标位置 | 迁移说明 |
|---|---:|---|---|
| `packages/harvester/src/harvester/providers/{base,fred,treasury,cboe_direct,sec,h41,openbb_provider,etf_market_data,etf_yfinance,external_indicators}.py` | 4,462 | `src/verity/providers/` | HTTP 调用改走 `verity.http.HttpClient`，保留 source ID |
| `packages/harvester/src/harvester/core/{source_spec,observation,provenance,availability}.py` | 850 | `src/verity/models.py` | 用 Pydantic v2 重写字典结构校验 |
| `packages/workbench/src/workbench/measurement/{neutral_pressure_measurement,public_residual_stress,stability_diagnostics,shadow_mass_model,professional_methods}.py` | 2,767 | `src/verity/measurement/` | 只搬核心计算逻辑，去掉工作区路径猜测 |
| `packages/workbench/src/workbench/measurement/{freshness_validator,quality_field_validator}.py` | 1,179 | `src/verity/measurement/quality.py` | 改用 `pandera` 简化表质量检查 |
| `packages/workbench/src/ml/{regime_detector,confidence_calibration}.py` | 906 | `src/verity/measurement/regime.py` | 作为可选 `ml` 依赖（`hmmlearn` / `scikit-learn`） |
| `packages/workbench/src/workbench/judgment/{layer,synthesizer,neutral_state,promotion_gate,trade_decision_layer,trade_risk_gate}.py` | 2,801 | `src/verity/judgment/` | 改为接收 Pydantic/DataFrame 的纯函数 |
| `packages/workbench/src/workbench/surfaces/{build_signal_card,build_work_brief,build_current_status,build_next_actions,build_data_gaps,signal_consensus}.py` | 3,485 | `src/verity/surfaces/` | 改用 Jinja2 模板 + Pydantic 输出模型 |
