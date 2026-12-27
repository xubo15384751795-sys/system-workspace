# Verity V2

[English](README.md) | 简体中文

**可组合的金融机制引擎，用于对金融系统进行建模、求解与研究。**

Verity 将金融机制表达为可独立定义、组合、求解与分析的数学模型。

它的核心研究对象是**金融系统本身**，而不是报告、信号或发布状态。

## 研究目标

Verity 提供用于研究以下问题的计算环境：

- 金融资产负债表与会计恒等式。
- 融资、抵押品、杠杆与流动性约束。
- 市场出清与价格形成。
- 动态反馈与金融传染。
- 参数辨识与隐状态估计。
- 情景分析、敏感度与系统稳定性。

## 计算模型

```text
金融观测与假设
      ↓
变量、参数与方程
      ↓
独立金融机制
      ↓
组合金融系统
      ↓
结构编译
      ↓
数值求解与分析
      ↓
研究结果
```

金融机制可以包含代数方程、会计恒等式、约束条件、微分方程与分段条件关系。

不同机制可以组合成更大规模的系统，而无需将所有机制重写为单一扁平数值函数。

## 系统架构

| 层级 | 职责 | 位置 |
| --- | --- | --- |
| Julia | 符号建模、系统组合、结构编译与数值求解 | `engine/`（`VerityEngine`） |
| Python | 金融数据、测量、统计分析、参数估计与独立数值模型 | `python/`（`python/src/verity/`） |
| TypeScript | 实验配置、执行接口、SDK 与用户交互 | `runtime/` |
| Research | 按金融研究专题组织的推导、实验与验证（与正式模块分离） | `research/` |
| 数据与产物 | 观测数据、参数、实验输入与计算结果 | `data/`、`artifacts/` |

每个计算层均保持独立可用。

## 技术栈

### Julia（`engine/Project.toml`）

- **已安装（V01）**：`ModelingToolkit.jl`、`Symbolics.jl`、`OrdinaryDiffEq.jl`、`NonlinearSolve.jl`、`SparseArrays`、`Pkg`、`Test`。

### Python（`python/pyproject.toml`，Python 3.12 + `uv`）

- **已安装**：`NumPy`、`pandas`、`PyArrow`、`HTTPX`、`Tenacity`、`Pydantic`、`Pandera`、`Jinja2`、`pytest`、`Ruff`。
- **选定基线（按需安装）**：`SciPy`、`SymPy`、`statsmodels`、`scikit-learn`、`hmmlearn`、`DuckDB`、`Pyright`、`Matplotlib`、`Plotly`、`lxml`、`openpyxl`、`exchange-calendars`、`Typer`、`Rich`。

### TypeScript（`runtime/package.json`，Node 24）

- **已安装**：`TypeScript`、`@types/node`、`node:test`。
- **选定基线（按需安装）**：`pnpm`、`JSON Schema` / `Ajv`、`Biome`、`Vitest`、`React` / `Vite` / `ECharts` / `KaTeX`。

### 设计决策

- 使用成熟数学计算库，不自研通用求解器。
- 使用 ModelingToolkit 承担符号系统组合与结构编译。
- 不需要符号组合的数值模型继续使用直接的 Python 实现。
- 不要求同一模型在多种语言中重复实现等价版本。
- 金融领域定义与应用交互接口保持分离。

## 研究原则

1. 区分会计恒等式、行为假设、经验关系与数值近似。
2. 保留金融变量的经济含义与量纲单位。
3. 区分观测值、估计值、假设值与模拟值。
4. 将数学可行性与金融可行性分开检验。
5. 保留未知量，不静默伪造缺失值。
6. 在适用处使用解析解或独立参考实现验证数值结果。
7. 仅在具体研究问题需要时引入复杂度。

## 开发路线图

- **V01** *（已完成）* — 金融机制建模与组合（`VerityEngine`：`Funding`、`Portfolio`、`Market`、`mtkcompile`、SciML 求解与 `P_floor` 边界回调、结构 Jacobian 稀疏分析）。
- **V02** *（下一步）* — 应用运行时与执行接口（TypeScript 编排调用 Python 与 Julia）。
- **V03** — 真实金融系统与领域机制（央行资产负债表、货币市场、融资约束）。
- **V04** — 观测数据、参数辨识与隐状态估计。
- **V05** — 情景、敏感度、稳定性与传染分析。
- **V06** — 交互式研究工作台。
- **V07** — 独立仓库（`git subtree split --prefix=v2 -b v2-main`）。

## 当前状态

- **V01（`engine/`）**：独立 Julia 包 `VerityEngine` 已实现并通过验证（`66/66` 项测试通过，覆盖解析校验、$n \in \{1, 10, 100\}$ 结构编译与 $8n+1$ 稀疏结构 Jacobian、单主体融资机制局部替换以及 `P_floor` 边界终止）。
- **数据与管线基础（`python/`、`runtime/`）**：Python 数据采集（FRED Provider + Parquet 快照 + Pandera 质量校验 + SQLite WAL 运行账本）及初版 TypeScript CLI 封装（`runtime/src/`）已在本地验证。宏观统计模型（`neutral pressure`、`HMM`）及 TypeScript → Julia 运行时调用尚未实现。
- **技术选型依据**：参考外部 MechanismLab E01–E07 实验结论。实验验证过的能力只有在正式迁入 `v2/` 并通过验证后，才视为 Verity 已实现功能。

## 验证命令

### 1. Julia 金融机制引擎（`VerityEngine`）

```bash
cd v2/engine
julia --project=. -e 'using Pkg; Pkg.test()'
julia --project=. examples/run_minimal.jl
```

*（本机若未将 `julia` 加入 `PATH`，可使用 `JULIA_DEPOT_PATH="$HOME/MechanismLab/.julia" "$HOME/MechanismLab/.tools/julia-1.11.5/bin/julia"`。）*

### 2. Python 数据与计算内核

```bash
cd v2/python
uv run ruff check src tests
uv run pytest -q
uv run verity run --fixture
```

### 3. TypeScript 运行时

```bash
cd v2/runtime
npm run typecheck
npm run test:runtime
```

## 仓库位置

Verity V2 目前在原 Verity 仓库内独立开发。原项目保持独立不动，已有金融数据与有效数值实现按需选择性复用。

当前代码与数学实现结构见 [`ARCHITECTURE.md`](ARCHITECTURE.md)，开发规范见 [`AGENTS.md`](AGENTS.md)。
