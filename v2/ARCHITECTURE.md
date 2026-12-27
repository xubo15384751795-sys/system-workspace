# Architecture — Verity V2

This document tracks the **actual** mathematical and software structure currently implemented in `v2/`. It grows alongside working code rather than documenting unbuilt designs.

## 01. Mathematical Representation

The implemented financial contagion model (`VerityEngine`, V01) consists of $n$ heterogeneous leveraged funds $i \in \{1, \dots, n\}$ sharing one asset market with price $P(t)$.

- **Dynamic states ($2n + 1$):**
  - Per fund $i$: asset holdings $N_i(t)$ (units), debt $B_i(t)$ (currency).
  - Market: asset price $P(t)$ (currency per unit).
- **Per-fund parameters:** collateral haircut $h_i$, liquidation speed $\kappa_i$, borrowing rate $r_i$, initial holdings $N_{i,0}$, initial debt $B_{i,0}$ (and optional leverage-surcharge parameters $\ell_{0,i}, \beta_i$).
- **Market parameters:** fundamental price $P^*$, initial price $P_0$, mean-reversion speed $\eta$, price-impact coefficient $\lambda$, liquidation floor $P_{\text{floor}}$.
- **Algebraic & behavioral relations:**
  - Securities valuation (identity, `accounting.jl`): $V_i = P N_i$
  - Total assets (identity, `accounting.jl`): $A_i = V_i + X_i$ (simplified liquidation model sets $X_i = 0$)
  - Equity / net worth (identity, `accounting.jl`): $E_i = A_i - B_i$
  - Leverage (feasible-domain indicator, `accounting.jl`): $L_i = A_i / E_i$ for $E_i > 0$, `NaN` otherwise
  - Collateral value (identity, `funding.jl`): $C_i = P N_i$
  - Borrowing capacity (linear haircut, `funding.jl`): $F_i = \max((1 - h_i) C_i, 0)$
  - Borrowing capacity (excess-debt-surcharged alternative, `funding.jl`):
    $$S_i = \beta_i \max(B_i - \ell_{0,i} C_i, 0), \qquad F_i = \max((1 - h_i) C_i - S_i, 0)$$
    (`clamp_nonnegative = false` reproduces legacy E07, where unclamped $F_1$ reaches $-271.22$ across 219/301 saved points.)
  - Funding cost (observed flow only, not coupled to $\dot B_i$ or $\dot X_i$): $\text{cost}_i = r_i B_i$
  - Funding shortfall (constraint): $G_i = \max(B_i - F_i, 0)$
  - Forced liquidation flow (piecewise behavioral rule):
    $$q_i = \begin{cases} \kappa_i G_i / P & \text{if } N_i > 0 \text{ and } G_i > 0 \\ 0 & \text{otherwise} \end{cases}$$
- **Differential equations:**
  $$\frac{dN_i}{dt} = -q_i, \qquad \frac{dB_i}{dt} = -P q_i, \qquad \frac{dP}{dt} = \eta (P^* - P) - \lambda \sum_{i=1}^{n} q_i$$
  Under the simplified no-cash-flow / no-interest / no-fee liquidation assumption, equity satisfies $\frac{dE_i}{dt} = N_i \frac{dP}{dt}$ (liquidation alone does not change equity).
- **Domain boundary:** simulation terminates when $P(t) = P_{\text{floor}}$ (root-found via continuous callback), keeping solver termination distinct from financial solvency.

## 02. Mechanism Implementation

All symbolic financial mechanisms live in the standalone Julia package `v2/engine/` (`VerityEngine`):

| Mechanism / Layer | File | Entry Points | Role |
| --- | --- | --- | --- |
| Package entrypoint | `engine/src/VerityEngine.jl` | `t`, `D`, exports | Defines independent time variable and wires mechanism/system files |
| Accounting (L1 mechanism) | `engine/src/accounting.jl` | `build_accounting` | Purely algebraic balance-sheet identities ($V, A, E$) and solvency-domain leverage $L$ |
| Funding (L1 mechanism) | `engine/src/funding.jl` | `build_funding`, `build_funding_surcharged` | Collateral valuation, validated economic domain ($0 \le h \le 1$, $r, \ell_0, \beta \ge 0$, finite), non-negative borrowing capacity, observed `cost`, and shortfall $G_i$ |
| Portfolio (L1 mechanism) | `engine/src/portfolio.jl` | `build_portfolio`, `build_cash_portfolio` | Simplified liquidation-only ODEs ($N, B$) and cash-interest stock-flow ODEs ($N, B, X$) with external `interest` input |
| Liquidity (L1 mechanism) | `engine/src/liquidity.jl` | `build_cash_buffer_liquidity` | Cash-buffer pecking order ($X_a, m_c, q, m$) with reserve floor $X_{\min}$ and positive price guard $p_{\min}$ |
| Market (L1 mechanism) | `engine/src/market.jl` | `MarketSpec`, `build_market` | Shared market price ODE driven by mean reversion and aggregate sales $q_{\text{total}}$ |
| Shared-market system (L2 system) | `engine/src/systems/shared_market.jl` | `FundSpec`, `build_fund`, `build_shared_market`, `compose_financial_system`, `analyze_structural_jacobian`, `solve_financial_system` | Uncompiled & compiled multi-fund shared-market composition, optional accounting attachment, strict `p_floor > 0`, native symbolic indexing, sparse Jacobian analysis, and SciML execution |
| Cash & liquidity systems (L2 system) | `engine/src/systems/cash_entity.jl` | `CashFundSpec`, `BufferedCashFundSpec`, `BufferedSharedMarketModel`, `build_cash_fund`, `build_buffered_cash_fund`, `build_cash_shared_market`, `build_buffered_cash_shared_market`, `compose_buffered_cash_shared_market`, `solve_cash_entity`, `solve_buffered_cash_shared_market` | Single-rate (`funding.cost -> portfolio.interest`) cash-interest & cash-buffer systems, single-source-of-truth model container, strict `p_floor > 0`, separate `stock_tol`/`flow_tol`, and explicit boundary semantics (`debt_repaid`, `holding_exhausted`, `equity_exhausted`, `zero_cash_balance`, `cash_payment_shortfall`) |

Each subsystem returns a native `ModelingToolkit.System` with its own variables and parameters; no custom wrapper class hierarchy exists around MTK.

## 03. System Composition

Composition is hierarchical using native `ModelingToolkit.compose`:

```text
financial_system
├── fund_1
│   ├── funding    (build_funding or build_funding_surcharged)
│   └── portfolio  (build_portfolio)
├── ...
├── fund_n
│   ├── funding
│   └── portfolio
└── market         (build_market)
```

- Inside `build_fund`, `funding` and `portfolio` are wired by symbolic equalities (`funding.P ~ P`, `portfolio.P ~ P`, `funding.N ~ portfolio.N`, `funding.B ~ portfolio.B`, `portfolio.G ~ funding.G`, `q ~ portfolio.q`).
- Inside `compose_financial_system`, all `n` funds couple to `market` via `f.P ~ market.P` and `market.q_total ~ sum(f.q for f in fund_systems)`.
- Swapping one agent's mechanism passes a different builder in `funding_builders[i]` (e.g., `build_funding_surcharged` for `fund_1` only) without touching other agents or market equations.

## 04. Compilation

`compose_financial_system` calls `ModelingToolkit.mtkcompile(raw)` directly:

| Agents $n$ | Raw Equations | Raw Unknowns | Compiled Dynamic States | Eliminated Observed Variables |
| ---: | ---: | ---: | ---: | ---: |
| 1 | 16 | 20 | 3 | 13 |
| 10 | 142 | 164 | 21 | 121 |
| 100 | 1,402 | 1,604 | 201 | 1,201 |

Algebraic variables ($C_i, F_i, \text{cost}_i, G_i, q_i, q_{\text{total}}$, and duplicated interface prices) are automatically eliminated into `observed(compiled)` while remaining queryable symbolically on the ODE solution (e.g., `sol[model.funds[1].funding.G]`).

`analyze_structural_jacobian` computes `calculate_jacobian(compiled; sparse = true)` and reports sparse non-zero indices and row counts without allocating a dense matrix. The shared-market baseline model's exact sparsity pattern is verified in `engine/test/runtests.jl`:

$$\operatorname{nnz}(J) = 8n + 1 \quad \text{out of } (2n + 1)^2$$

(9/9 at $n=1$, 81/441 at $n=10$, 801/40,401 = 1.98% at $n=100$).

## 05. Numerical Execution

`solve_financial_system` executes native SciML integration over `ODEProblem(model.compiled, [], tspan)`:

- Default solver: `OrdinaryDiffEq.Tsit5()` with `reltol = 1e-9`, `abstol = 1e-11`, `saveat = 0.1`, `tspan = (0.0, 30.0)`, `maxiters = 100_000`.
- Variable lookup: native symbolic equality (`findfirst(isequal(model.market.P), unknowns(model.compiled))`) rather than string matching.
- Boundary & termination classification: `ContinuousCallback` monitors `u[price_idx] - p_floor` with `rootfind = true` and `terminate!(integrator)`. Combined with `SciMLBase.successful_retcode(sol)` and `sol.t[end]`, `SimulationResult` distinguishes `"horizon"`, `"P_floor"`, and `"solver_failure"` alongside native `retcode` and `t_end`.
- Cash-interest entity (`systems/cash_entity.jl`, V01-C / V01-D): Models stocks $(N, B, X)$ [units, currency, currency] under rates $(q, b, m, \text{interest}, c)$ per unit model time $t$, with `portfolio.interest` wired directly from `funding.cost` (single financing rate `funding.r_p` per entity):
  $$\dot N = -q, \qquad \dot B = b - m, \qquad \dot X = Pq + b - m - \text{interest} - c$$
  yielding $\dot E = N\dot P - \text{interest} - c$ when composed with `build_accounting`. With `build_cash_buffer_liquidity` ($X_a = \max(X-X_{\min},0),\ m_c = \min(\kappa_c G, \kappa_x X_a),\ q = \max(\kappa_c G - m_c,0)/P,\ m = m_c + Pq,\ b=c=0$), entities deploy excess cash above $X_{\min}$ before forced selling and reduce identically to `shared_market` when $X_0=X_{\min}=r=0$. Solvers require strictly positive `p_floor > 0` for price-dividing models and distinguish valid `zero_cash_balance` ($X=0, \dot X \ge 0$) from `cash_payment_shortfall` ($X \le 0$ with $\dot X < 0$ or downward crossing), alongside `collateral_shortfall`, `equity_exhausted`, `holding_exhausted`, `debt_repaid`, and `P_floor`.
- `NonlinearSolve` is installed in `engine/Project.toml` for implicit equilibrium models in upcoming milestones.

## 06. Language Boundaries

Currently implemented boundaries:

- **Julia (`v2/engine/`)**: Completely standalone. Loaded and tested directly via `julia --project=.` inside `v2/engine/` with zero dependency on Python or TypeScript.
- **Python (`v2/python/`)**: Standalone Python 3.12 package (`python/pyproject.toml`, `python/src/verity/`) managed by `uv`, providing CLI entrypoint `verity` (`check`, `run --fixture|--panel|--fred`, `review`) emitting structured JSON on stdout.
- **TypeScript (`v2/runtime/`)**: Standalone Node/TypeScript project (`runtime/package.json`, `runtime/src/{contracts,experiment,engine}.ts`) invoking `uv run verity ...` inside `v2/python/` via `child_process.execFile` and parsing JSON output. TypeScript → Julia bindings are planned for V02 and are not yet implemented.
- **Research (`v2/research/`)**: Topic-organized research area; may import formal computation layers, while formal layers never depend on `research/` or `runtime/`.

## 07. Data Representation

Implemented in `v2/python/src/verity/`:

- **Tabular observations**: Parquet via PyArrow (`providers/snapshot.py`), preserving raw series frequencies without unconditional forward-fill, with SHA-256 snapshot digest and source metadata.
- **Source acquisition**: Official FRED REST API via `HTTPX` + `Tenacity` (`providers/fred.py`, requires `FRED_API_KEY`).
- **Validation**:
  - DataFrames validated by `Pandera` + frequency-aware business-day staleness checks (`measurement/measure.py`).
  - Domain contracts (`DataSnapshot`, `MeasurementResult`, `JudgmentResult`, `PublishedRun`, `ReviewResult`) validated by `Pydantic` (`contracts.py`).
- **Run state**: SQLite WAL ledger (`store.py`) recording runs and atomic `current` pointers; versioned artifact files are written before committing pointers, and failed/unimplemented-model runs never overwrite valid published runs.

## 08. Verification

| Layer | Suite / Command | Verified Scope |
| --- | --- | --- |
| Julia (`VerityEngine`) | `cd v2/engine && julia --project=. -e 'using Pkg; Pkg.test()'` | 66/66 checks: S01/S02/S03 analytical identities, $n \in \{1,10,100\}$ compilation & $8n+1$ structural Jacobian sparsity, MechanismLab E07 numerical parity, `fund_1` local replacement spillover, and `P_floor` root-finding termination |
| Julia example | `cd v2/engine && julia --project=. examples/run_minimal.jl` | End-to-end $n=10$ baseline vs `fund_1`-surcharged comparison |
| Python | `cd v2/python && uv run ruff check src tests && uv run pytest -q` | Lint clean + 4/4 tests covering fixture pipeline, quality-gate isolation, `FredProvider` mock transport, and Parquet snapshot integrity |
| TypeScript | `cd v2/runtime && npm run typecheck && npm run test:runtime` | `tsc --noEmit` clean + 2/2 tests including TS → Python CLI execution |
