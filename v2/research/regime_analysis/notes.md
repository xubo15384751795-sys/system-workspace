# V01-E — Financial Dynamics and Regime Analysis

## Reproducible Run

```bash
cd v2/research/regime_analysis
julia --project=../../engine run_regime_analysis.jl
```

Outputs:
- [e01_jacobian.csv](results/e01_jacobian.csv)
- [e02_feedback_index.csv](results/e02_feedback_index.csv)
- [e03_critical_boundaries.csv](results/e03_critical_boundaries.csv)
- [e04_spillover.csv](results/e04_spillover.csv)
- [fig_regime_analysis.svg](results/fig_regime_analysis.svg)

## Key Verified Results

### E01 — Piecewise Regime Dynamics & Local Jacobians
| Regime | Condition | State $(P, N, B, X)$ | $\max |J_{\text{analytical}} - J_{\text{FD}}|$ | $\max \operatorname{Re}(\lambda(J))$ |
| --- | --- | --- | ---: | ---: |
| `normal` | $G = 0$ | `(100, 100, 8000, 500)` | `1.587e-08` | `0.00000` |
| `cash_only` | $0 < d \le a$ | `(95, 100, 9000, 800)` | `4.092e-07` | `0.00000` |
| `mixed` | $0 < a < d$ | `(95, 100, 9000, 300)` | `3.807e-07` | **`+0.15232`** |
| `fire_sale` | $a = 0, d > 0$ | `(95, 100, 9000, 50)` | `3.807e-07` | **`+0.27469`** |

Crossing from `cash_only` into `mixed`/`fire_sale` switches the local maximum eigenvalue real part from `0` to strictly positive (`+0.152` → `+0.275`), quantitatively confirming the regime shift across $X_{\text{crit}} = X_{\min} + (\kappa_c / \kappa_x) G$.

### E02 — Feedback Stability Index $\mathcal{R} = \dfrac{(1-h)N\lambda}{hP}$ ($\eta = 0$)
- Cash-vs-sale funding-gap identity ($h = 0.10$, fixed $P$, $\Delta B = -100$):
  - **Cash repayment**: $\Delta G_{\text{cash}} = -100.0$
  - **Collateral sale**: $\Delta G_{\text{sale}} = -10.0$

| Target $\mathcal{R}$ | $\lambda$ | $G_0$ | Initial $\dot G$ | $G(1)$ | Final $\mathcal{R}$ |
| ---: | ---: | ---: | ---: | ---: | ---: |
| `0.50` | `0.052778` | `450.00` | `-17.9992` | `432.05` | `0.4654` |
| `1.00` | `0.105556` | `450.00` | `-0.0121` | `449.39` | `0.9319` |
| `1.50` | `0.158333` | `450.00` | `+17.9901` | `467.46` | `1.3997` |

*(Theoretical initial $\dot G = \kappa_c h (\mathcal{R} - 1) G_0$: `-18.0`, `0.0`, `+18.0`.)*

### E03 — Critical Boundary Arrival Times
- Increasing `X0` (`200 → 1500`) extends `t_cash`: `0.559 → 1.114 → 2.638 → 4.555`.
- Increasing `r` (`0.01 → 0.08`) compresses `t_cash`: `7.961 → 2.638 → 1.634 → 1.090`.
- Increasing `h` (`0.06 → 0.18`) pushes `peak_G` from `70` to `1210` and shortens `t_cash` (`3.641 → 1.612`), while reducing `peak_R` (`9.89 → 2.88`).
- Increasing `λ` (`0.10 → 1.20`) raises `peak_R` linearly (`0.947 → 11.368`).

### E04 — Systemic Spillover Transmission ($n = 10$ heterogeneous funds)
When only `fund_1`'s cash buffer drops from `1200` to `0` (`r = 0`, `fund_2` holds `X0 = 400`):
- Cross-agent transmission term onto `fund_2` $(1 - h_2) N_2 \lambda \sum_{j \ne 2} q_j$ peaks at **`+21.3908`**.
- Shared market price drops by `max|ΔP| = 0.4683`, transmitting an equity loss of **`-8.0080`** to `fund_2`.
- Full data in [e04_spillover.csv](results/e04_spillover.csv).
