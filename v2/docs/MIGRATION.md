# Verity V2 迁移映射（W00）

> 只读定位旧项目核心业务资产，作为 W01 实际迁移的依据。不修改旧项目，不引入新治理层。

## 1. 业务链路与核心数据流

```text
Data/harvester/exports/latest/data/*.parquet
  ├── Harvester   → benchmark_panel / cross_asset_daily_panel / proxy_candidate_panel
  ├── Measurement → neutral_pressure (M/D) + freshness/quality + HMM regime (compression/volatile/crisis)
  ├── Judgment    → judgment + promotion_gate + trade_decision (stance × size) + risk_gate
  └── Surfaces    → SQLite WAL 事务 + current 指针 + signal_card / work_brief / status / next_actions

旁路：Learning / Audit → 复盘（evaluate_pending / claim_evaluator）、快照归档、健康检查
```

## 2. 迁移映射表

分类说明：`REUSE` 直接复用 · `SIMPLIFY` 保留功能简化实现 · `REWRITE` 保留业务逻辑用新骨架重写 · `DROP` 不再迁移

| 业务模块 | 旧实现路径 | 核心功能 | 输入与输出 | V2 已有实现 | 迁移建议 |
|---|---|---|---|---|---|
| **Harvester** | `packages/harvester/src/harvester/providers/{fred,treasury,cboe_direct,sec,h41}.py` | 官方宏观源抓取（FRED / Treasury / CBOE / SEC / H.4.1） | **入**：API/URL（`FRED_API_KEY`）<br>**出**：长表 `(date, series_id, value, ...)` | `http.py`（`httpx` + `tenacity`）、`providers/__init__.py` | **SIMPLIFY**：优先走官方 REST/文件 API，HTTP 与重试统一交给 `httpx` + `tenacity`，解析用 `lxml`/`openpyxl`（按需） |
| **Harvester** | `packages/harvester/src/harvester/providers/{etf_market_data,etf_yfinance,openbb_provider,external_indicators}.py` | ETF 日线链（Tiingo / Massive / yfinance）、OpenBB 路由、外部指标 | **入**：ETF 列表 + provider env key<br>**出**：OHLCV / 外部长表 | `http.py`、`providers/__init__.py` | **SIMPLIFY**：先只迁主用源；按需挂 OpenBB/外部 CSV，避免过早引入重依赖 |
| **Harvester** | `packages/harvester/src/harvester/cross_asset_panel.py`、`operators/refresh_{cross_asset_panel,etf_panel}.py` | 合成跨资产日频面板与派生特征列（收益率/波动率/回撤） | **入**：OHLCV + `configs/data/etf_universe.yaml`<br>**出**：`cross_asset_daily_panel.parquet` | `store.py` | **SIMPLIFY**：拆掉 workspace 路径解析，直接输出 Parquet |
| **Harvester** | `packages/harvester/src/harvester/core/{source_spec,observation,provenance,availability}.py` | 序列规格、观测结构、来源元数据 | **入**：`configs/source_registry.yaml`、`packages/harvester/configs/series_registry.yaml`<br>**出**：校验后的 dict | `config.py`（`pydantic-settings`） | **REWRITE**：用 Pydantic v2 模型替代手写 dict 校验 |
| **Harvester** | `packages/harvester/src/harvester/release.py`、`core/exporter.py`、`core/canonical_*.py` | 文件系统不可变 release、manifest、digest、双轨 ID 链 | **入**：Parquet + 报告<br>**出**：`Data/harvester/exports/<release>/` | `store.py`（SQLite WAL + SHA-256） | **DROP / REWRITE**：发布指针与校验交给 `store.py` |
| **Measurement** | `packages/workbench/src/workbench/measurement/neutral_pressure_measurement.py` | `M`（资金错配）/`D`（市场约束）滚动 causal z-score（756/126）与状态分级 | **入**：`benchmark_panel.parquet`<br>**出**：`history` DataFrame + `neutral_pressure_snapshot.json` | `measurement/__init__.py` | **REWRITE**：核心数学仅 ~80 行，剥掉 `canonical_ids`/`provenance` 壳写成纯函数 |
| **Measurement** | `packages/workbench/src/workbench/measurement/{freshness_validator,quality_field_validator}.py` | 交易日滞后检查、carry-forward 窗口、质量字段门禁 | **入**：Parquet + `configs/freshness_policy.yaml`<br>**出**：`quality_validation.json`、freshness report | 无（目标栈：`pandera` + `exchange_calendars`） | **SIMPLIFY**：保留阈值与业务语义，用 **Pandera** 替代 DataFrame 校验，用 **exchange_calendars** 替代交易日/休市判断 |
| **Measurement** | `packages/workbench/src/ml/{regime_detector,confidence_calibration}.py` | 3 状态 HMM（`compression`/`volatile`/`crisis`），PCA 排序 + numpy EM 回退 + 退化检查 | **入**：`benchmark_panel.parquet`（756 日窗口，≥50% 覆盖率）<br>**出**：`regime_hmm.json` | 无（目标栈：`hmmlearn` + `scikit-learn`；后续研究对照用 `statsmodels`） | **REUSE / SIMPLIFY**：统一用 **hmmlearn**（并明确区分 **filtered vs smoothed probability**，严禁把全样本 `predict_proba()` 当实时信号） |
| **Measurement** | `packages/workbench/src/workbench/measurement/professional_methods.py`、`public_residual_stress.py`、`shadow_mass_model.py`、`stability_diagnostics.py` | 扩展统计方法（robust z-score / PIT / CUSUM / Kalman / CISS / absorption ratio 等） | **入**：时序/面板<br>**出**：统计特征 | 无 | **DROP（W01 暂不迁）**：主链不依赖；后续需要哪个函数再单摘 |
| **Judgment** | `packages/workbench/src/workbench/judgment/{neutral_state,synthesizer,layer}.py` | 死区/方向比较、Claim→Judgment 合成、判断卡片生成 | **入**：`neutral_pressure_snapshot`、`regime_hmm`、`quality_validation`<br>**出**：`judgment/latest.json` | `judgment/__init__.py` | **REWRITE**：删掉 `caselab`/`k_gate`/`x_gate` 死输入与 `canonical_ids` 信封，保留纯判断规则 |
| **Judgment** | `packages/workbench/src/workbench/judgment/promotion_gate.py`、`claim_ladder.py` | 置信度与 claim ceiling 晋升门禁、允许/禁用措辞 | **入**：`judgment` + `regime_hmm`<br>**出**：`promotion_gate.json`（`PASS`/`WATCH`/`BLOCKED`） | 无 | **SIMPLIFY**：只留置信度/HMM/新鲜度/claim_ceiling 规则，去掉 `caselab`/`k_gate`/`x_gate` |
| **Judgment** | `packages/workbench/src/workbench/judgment/{trade_decision.py,trade_decision_layer.py,trade_risk_gate.py}` | 风险映射：`determine_stance` × `determine_size` → `compose_trade_fields` + 7 条风控检查 | **入**：`judgment`、`promotion_gate`、`neutral_pressure`、`hmm_audit`<br>**出**：`trade_decision/latest.json`、`risk_gate.json` | 无 | **REWRITE**：保留核心映射函数和硬约束（禁止实盘、缺依据降仓）；去掉空的 `paper_world_model` 和已删 `velocity_gate` 死分支 |
| **Surfaces** | `system_runtime/{publish_transaction,publish_admission}.py`、`verity/runtime/{_current_publish,run_bundle}.py` | 两阶段文件系统发布、准入检查、当前指针切换 | **入**：candidate 目录<br>**出**：`Output/current/` | `store.py`（SQLite WAL `commit_run` + `get_pointer`） | **DROP**：已由 `store.py` 替代（顺序：先写完不可变 Parquet，再提交 SQLite 指针） |
| **Surfaces** | `packages/workbench/src/workbench/surfaces/{build_signal_card,build_work_brief,build_current_status,build_next_actions,build_data_gaps,signal_consensus}.py` | 生成信号卡、工作简报、状态 JSON、数据缺口、下一步动作、共识 | **入**：`neutral_pressure`、`judgment`、`trade_decision`、`regime_hmm`、`freshness`<br>**出**：JSON + Markdown | `surfaces/__init__.py`（目标栈：`jinja2` + `matplotlib`） | **REWRITE**：Pydantic 输出模型 + **Jinja2** 模板（`signal_card.md.j2` / `daily_brief.md.j2` / `data_gaps.md.j2`） |
| **Learning / Audit** | `packages/learning_hub/src/system_learning/operators/{archive_daily_snapshots,market_feedback}.py`、`workbench/judgment/evaluate_pending.py` | 历史快照归档、事后收益评估与待评估队列 | **入**：历史判断 + 行情序列<br>**出**：eval log / feedback JSON | 无（目标栈：**DuckDB** 直查 Parquet + `statsmodels`/`scikit-learn`） | **SIMPLIFY（旁路，W02+）**：用 DuckDB SQL 直查 `history/*.parquet`，不把历史快照全导入数据库 |
| **Learning / Audit** | `packages/learning_hub/src/system_learning/operators/{claim_evaluator,claim_ladder_tracker,ingest_daily_run_to_hub,run_learning_hub_ingest}.py`、`tools/audit/*` | Claim 持续性追踪、Learning Hub 账本入库、架构/治理自检 | **入**：运行产物 + 治理 YAML<br>**出**：账本/审计报告 | 无 | **DROP（移出默认主链）**：仅按需参考，不阻塞 V2 独立运行 |
| **基础设施/旧壳** | `system_runtime/{external_http,pipeline,plan_apply,schedule_slots,canonical_ids,observability,events,daily_heartbeat,minimum_monitoring}.py`、`verity/runtime/*`、`packages/orchestration/`、`scripts/`（134 shim） | 3 套 HTTP 网关、2 套 DAG 运行器、治理冻结、积分制、转发壳 | — | `config.py` / `http.py` / `store.py` / `pipeline.py` / `cli.py` | **DROP**：不要迁移 |

## 3. 核心数学与业务规则位置

| 逻辑 | 旧位置 | 关键细节 |
|---|---|---|
| **Neutral Pressure (`M` / `D`)** | `packages/workbench/src/workbench/measurement/neutral_pressure_measurement.py` | `M` = 均値 z-score(`DERIVED:CP_TBILL_SPREAD`, `DERIVED:SOFR_IORB_SPREAD`, `FRED:NFCICREDIT`)；`D` = 均值 z-score(`FRED:NFCIRISK`, `CBOE:MOVE`, `DERIVED:SPX_ROLL_SPREAD`)；滚动窗口 `756` 日、`min_periods=126`、裁剪 `[-4, 4]`；共享工作日历 + `ffill(limit=5)`；至少 2 个有效分量；20 日变化量 `velocity_20d`，阈值 `> 0.2` 计为恶化；双指标均值分级：`>=1.0` `BROAD_PRESSURE_HIGH`、`>=0.35` `PRESSURE_BUILDING`、`<= -0.35` `PRESSURE_EASING`、否则 `PRESSURE_BALANCED`（缺任一返回 `PRESSURE_READOUT_UNAVAILABLE`） |
| **HMM Regime** | `packages/workbench/src/ml/regime_detector.py`、`confidence_calibration.py` | 3 状态 `GaussianHMM`（`compression` / `volatile` / `crisis`，`hmmlearn` 优先、numpy Baum-Welch EM 回退）；`train_window=756`、覆盖率 `>=50%`、PCA 标准化后按方差排序；退化守卫：`_MAX_DOMINANT_PROB=0.99`、`_MAX_STATE_SHARE=0.90`；后验平滑地板 `_POSTERIOR_EPISTEMIC_FLOOR=0.05` |
| **晋升规则** | `packages/workbench/src/workbench/judgment/promotion_gate.py`、`claim_ladder.py` | 分层置信度（`trade_confidence` vs `mechanism_confidence`）、`claim_ceiling` 分级（`diagnostic_watch_only` / `mechanism_hypothesis` / `structural_diagnostic_with_caveats` / `structural_diagnostic`）控制允许/禁用措辞 |
| **风险映射** | `packages/workbench/src/workbench/judgment/trade_decision.py`、`trade_decision_layer.py`、`trade_risk_gate.py` | 核心三函数：`determine_stance`（行 74）、`determine_size`（行 118）、`compose_trade_fields`（行 157）；`effective_size = size * weight`（`RISK_ON=1.0`, `RISK_REDUCE=0.5`, `RISK_OFF/WATCH=0.0`）；硬约束：第一阶段禁止实盘、缺 `system_sources`/`invalidation`/`asset_scope`/`time_horizon` 为 `FAIL`、`effective>=0.5` 且 grade `C/D` 拦控 |

## 4. `v2/` 已完成内容（避免重复建设）

- `v2/pyproject.toml`：独立 Python 3.13 包与依赖声明（无旧仓依赖）
- `v2/src/verity/config.py`：`pydantic-settings` 单一配置入口（`VERITY_*`）
- `v2/src/verity/http.py`：`httpx` + `tenacity` 重试 HTTP 客户端
- `v2/src/verity/store.py`：SQLite WAL ACID 事务、`runs`/`artifacts`/`pointers` 表、`commit_run`、`get_pointer`
- `v2/src/verity/pipeline.py`：`graphlib.TopologicalSorter` DAG 运行器与 `blocking` 上游失败阻断
- `v2/src/verity/cli.py`：极简 `check` / `run` 入口
- `v2/tests/test_smoke.py`：4 项冒烟测试已通过（0.19s）

## 5. 阻碍独立迁移的真实依赖与缺失项

1. **旧项目核心文件耦合了信封/路径层**：`neutral_pressure_measurement.py`、`layer.py`、`promotion_gate.py`、`synthesizer.py` 直接 import 了 `system_runtime.{canonical_ids,paths}` 和 `verity.runtime.{runtime_io,_artifact_provenance}`——迁移时剥离成纯函数即可。
2. **代码里残留已删模块的死分支**：`layer.py` / `promotion_gate.py` / `trade_decision_layer.py` 仍读 `CASELAB_DIR`、`K_GATE_PATH`、`X_GATE_PATH`、`PAPER_WORLD_MODEL_DIR`（在 `v2/` 中直接删除）。
3. **真实缺失的输入/配置文件**：
   - `governance/risk_policy.yaml` **不存在**（`trade_risk_gate.py:29` 引用但实际规则写在代码里）。
   - `Data/paper_world_model/` **为空目录**（`trade_decision_layer.py` 对它做降级处理，W01 不必依赖它）。
   - `Output/judgment/`、`Output/trade_decision/`（含 `publish_candidate/` 下同名目录）**均为空**，没有现成的 `judgment.json` / `promotion_gate.json` / `trade_decision.json` / `risk_gate.json` 对照样本。
4. **外部凭证**：在线拉取 `fred.py` / `h41.py` 需要 `FRED_API_KEY`；Tiingo/Massive ETF 需对应 env key；离线验证可以直接读旧项目 `Data/harvester/exports/latest/data/`。
5. **虚拟环境遮蔽与 Python 基线**：旧 `.venv` 为 Python 3.13 且装有同名 editable 包 `verity`。V2 基线已确定为 **Python 3.12**（本机已安装 `/usr/bin/python3.12`，即 `Python 3.12.3`），W01 开始前执行 `uv venv --python 3.12` 建立独立 `v2/.venv` 并通过 `uv.lock` 锁定实际验证过的版本。

## 5.1 五个高杠杆库的直接替换点

| 成熟库 | 替代的旧自制代码 |
|---|---|
| **Pandera** | `freshness_validator.py` / `quality_field_validator.py` / `harvester/quality/` / 手写 DataFrame 列与值域断言 |
| **Pydantic** | `harvester/core/{source_spec,observation,provenance}.py` 与散落在 150 个文件中的手写 `isinstance` dict 契约校验 |
| **DuckDB** | 历史快照遍历、跨 Parquet 聚合查询与复盘对齐脚本 |
| **Tenacity** | 3 套 HTTP 网关里的手写 retry/backoff 循环 |
| **Jinja2** | `surfaces/build_*.py` 中的手工 Markdown/HTML 字符串拼接 |

## 6. 现有可复用的配置、数据快照与输出样本

- **配置（可直接参考）**：
  - `configs/source_registry.yaml`（数据源路由语义）
  - `configs/data/etf_universe.yaml`（ETF 标的列表）
  - `configs/freshness_policy.yaml`（新鲜度 TTL 规则）
  - `packages/harvester/configs/series_registry.yaml`（采集序列目录）
- **数据快照（`Data/harvester/exports/latest` → `2026-08-23-r1`）**：
  - `benchmark_panel.parquet`（2.0 MB，**367,002 × 13**，75 个序列，`1945-10-01` → `2026-08-24`；**neutral pressure 所需的 6 个序列全部齐全**）
  - `cross_asset_daily_panel.parquet`（19 MB，**195,702 × 13**，`1993-01-29` → `2026-08-21`）
  - `proxy_candidate_panel.parquet`（294 KB，**34,509 × 9**，5 个序列，`1975-01-17` → `2026-08-21`）
- **有效输出样本（可用于迁移数值/结构对照）**：
  - `Output/current/neutral_pressure_snapshot.json`（实测样本：`M=None`、`D=-0.8931`、`main_pressure=PRESSURE_READOUT_UNAVAILABLE`；注：`benchmark_panel` 6 序列齐全，迁入后需核对 `M=None` 是窗口/carry-forward 导致还是当时数据缺口）
  - `Output/ml_signals/daily/regime_hmm.json`（实测样本：`compression`、`prob=0.49813`、`raw_prob=0.52285`、`usable_for_core_judgment=True`）
  - `Output/current/{signal_card,work_brief,status,signal_consensus,evidence_grade_report,framework_output}.json` 与对应 `.md`

## 7. 建议的 W01 实施范围（最小闭环，离线可验证）

目标：**不联网、不迁 Harvester 在线抓取**，直接读取旧项目 `Data/harvester/exports/latest/data/benchmark_panel.parquet`，在 `v2/` 中跑通 **Measurement → Judgment → Surfaces** 离线主链，并与现有样本对齐：

1. 在 `v2/src/verity/measurement/` 实现 `neutral_pressure.py`（纯函数，含 `M`/`D` 历史与快照 Pydantic 模型）+ `quality.py`（基础列/新鲜度/覆盖率检查）+ `regime.py`（从旧 `regime_detector.py` 复用 HMM 逻辑）。
2. 在 `v2/src/verity/judgment/` 实现 `engine.py`（精简整合 `neutral_state` + `layer` + `promotion_gate` + `trade_decision` + `trade_risk_gate`，去掉 caselab / k_gate / x_gate / paper_world_model 死分支）。
3. 在 `v2/src/verity/surfaces/` 实现 `render.py`（输出 `signal_card.json` / `signal_card.md` / `status.json`，并通过 `store.py` 原子提交到 `current` 指针）。
4. 接入 `v2/src/verity/cli.py` 的 `verity run --panel <path>`，用 `pipeline.py` 串联上述步骤并补充单元测试：
   - 对比 `neutral_pressure` 的 `D`（参考样本 `-0.8931`）并查明 `M` 的实测值与旧样本差异。
   - 对比 `regime_hmm` 的状态分布与退化守卫字段。
   - 验证 `store.get_pointer("current")` 原子推进及上游失败阻断。

在线采集（`providers/`，FRED / H.4.1 / ETF）放到 **W02**；旁路复盘与健康检查放到 **W03**。
