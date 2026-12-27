# Verity V2

English | [简体中文](README.zh-CN.md)

**A composable financial mechanism engine for modeling, solving, and studying financial systems.**

Verity expresses financial mechanisms as mathematical models that can be independently defined, composed, solved, and analyzed.

Its primary research objects are financial systems, rather than reports, signals, or publication states.

## Purpose

Verity provides a computational environment for studying:

- Financial balance sheets and accounting identities.
- Funding, collateral, leverage, and liquidity constraints.
- Market clearing and price formation.
- Dynamic feedback and financial contagion.
- Parameter identification and latent state estimation.
- Scenario analysis, sensitivity, and system stability.

## Computational Model

```text
Financial observations and assumptions
                 ↓
Variables, parameters, and equations
                 ↓
Individual financial mechanisms
                 ↓
Composed financial system
                 ↓
Structural compilation
                 ↓
Numerical solution and analysis
                 ↓
Research results
```

Financial mechanisms may contain algebraic equations, accounting identities, constraints, differential equations, and conditional relationships.

Models can be composed into larger systems without requiring every mechanism to be rewritten as part of a single numerical function.

## Architecture

| Layer | Responsibility | Location |
| --- | --- | --- |
| Julia | Symbolic modeling, system composition, structural compilation, and numerical solution | `engine/` (`VerityEngine`) |
| Python | Financial data, measurement, statistics, estimation, and independent numerical models | `python/` (`python/src/verity/`) |
| TypeScript | Experiment configuration, execution interfaces, SDK, and user interaction | `runtime/` |
| Research | Topic-organized derivations, notebooks, and experiments (separate from formal modules) | `research/` |
| Data & Artifacts | Observations, parameters, experiment inputs, and computational results | `data/`, `artifacts/` |

Each computational layer remains independently usable.

## Technology Stack

### Julia (`engine/Project.toml`)

- **Installed (V01)**: `ModelingToolkit.jl`, `Symbolics.jl`, `OrdinaryDiffEq.jl`, `NonlinearSolve.jl`, `SparseArrays`, `Pkg`, `Test`.

### Python (`python/pyproject.toml`, Python 3.12 + `uv`)

- **Installed**: `NumPy`, `pandas`, `PyArrow`, `HTTPX`, `Tenacity`, `Pydantic`, `Pandera`, `Jinja2`, `pytest`, `Ruff`.
- **Target baseline (install when implemented)**: `SciPy`, `SymPy`, `statsmodels`, `scikit-learn`, `hmmlearn`, `DuckDB`, `Pyright`, `Matplotlib`, `Plotly`, `lxml`, `openpyxl`, `exchange-calendars`, `Typer`, `Rich`.

### TypeScript (`runtime/package.json`, Node 24)

- **Installed**: `TypeScript`, `@types/node`, `node:test`.
- **Target baseline (install when implemented)**: `pnpm`, `JSON Schema` / `Ajv`, `Biome`, `Vitest`, `React` / `Vite` / `ECharts` / `KaTeX`.

### Design Decisions

- Use established mathematical libraries instead of developing general-purpose solvers.
- Use ModelingToolkit for symbolic system composition and compilation.
- Retain direct Python numerical implementations where symbolic composition is unnecessary.
- Do not require equivalent implementations of every model in multiple languages.
- Keep financial domain definitions separate from application interfaces.

## Research Principles

1. Distinguish accounting identities, behavioral assumptions, empirical relationships, and numerical approximations.
2. Preserve the economic meaning and units of financial variables.
3. Distinguish observed, estimated, assumed, and simulated quantities.
4. Treat mathematical feasibility and financial feasibility separately.
5. Preserve unknown quantities rather than silently fabricating values.
6. Validate numerical results against analytical solutions or independent references when appropriate.
7. Introduce complexity only when required by a concrete research problem.

## Development Roadmap

- **V01** *(implemented)* — Financial mechanism modeling and composition (`VerityEngine`: `Funding`, `Portfolio`, `Market`, `mtkcompile`, SciML solver & `P_floor` callback, structural Jacobian analysis).
- **V02** *(next)* — Application runtime and execution interfaces (TypeScript orchestrating Python and Julia).
- **V03** — Real financial systems and domain mechanisms (central bank balance sheets, money markets, funding constraints).
- **V04** — Observation data, parameter identification, and state estimation.
- **V05** — Scenario, sensitivity, stability, and contagion analysis.
- **V06** — Research workbench.
- **V07** — Independent repository (`git subtree split --prefix=v2 -b v2-main`).

## Current Status

- **V01 (`engine/`)**: Standalone Julia package `VerityEngine` implemented and verified (`66/66` tests passing, including analytical checks, $n \in \{1, 10, 100\}$ compilation and $8n+1$ structural Jacobian sparsity, local funding-mechanism substitution, and `P_floor` boundary termination).
- **Data & Pipeline Foundation (`python/`, `runtime/`)**: Minimal Python data acquisition (`FRED` provider + Parquet snapshots + Pandera validation + SQLite WAL run ledger) and initial TypeScript CLI wrapper (`runtime/src/`) verified locally. Macro statistical models (`neutral pressure`, `HMM`) and Julia-to-TypeScript runtime bindings are not yet implemented.
- **Technology Selection Basis**: Informed by external MechanismLab E01–E07 experiments. Experimental capabilities are not treated as implemented Verity features until ported and verified here.

## Verification Commands

### 1. Julia Mechanism Engine (`VerityEngine`)

```bash
cd v2/engine
julia --project=. -e 'using Pkg; Pkg.test()'
julia --project=. examples/run_minimal.jl
```

*(If `julia` is not on `PATH` on this machine, invoke with `JULIA_DEPOT_PATH="$HOME/MechanismLab/.julia" "$HOME/MechanismLab/.tools/julia-1.11.5/bin/julia"`.)*

### 2. Python Data & Kernel

```bash
cd v2/python
uv run ruff check src tests
uv run pytest -q
uv run verity run --fixture
```

### 3. TypeScript Runtime

```bash
cd v2/runtime
npm run typecheck
npm run test:runtime
```

## Repository

Verity V2 currently resides inside the original Verity repository during development. The original project remains separate; existing financial data and useful numerical implementations may be reused selectively.

See [`ARCHITECTURE.md`](ARCHITECTURE.md) for current implementation structure and [`AGENTS.md`](AGENTS.md) for development guidelines.
