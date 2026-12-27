# V01-D — Funding and Liquidity Feedback Experiments

## Mathematical Mechanism

Reusing `accounting.jl`, `funding.jl`, `portfolio.jl`, and `market.jl` with a
single financing rate parameter (`funding.cost -> portfolio.interest`) and base
closure `b = 0, c = 0`:

$$X_a = \max(X - X_{\min}, 0)$$
$$m_c = \min(\kappa_c G,\; \kappa_x X_a)$$
$$q = \begin{cases} \dfrac{\max(\kappa_c G - m_c, 0)}{P} & N > 0 \text{ and } P \ge p_{\min} \\ 0 & \text{otherwise} \end{cases}$$
$$m = m_c + P q$$

Stock dynamics:
$$\dot N = -q, \qquad \dot B = -m_c - P q, \qquad \dot X = -m_c - \text{interest}$$
$$\dot E = N \dot P - \text{interest}$$

## Reproducible Run

```bash
cd v2/research/liquidity_feedback
julia --project=../../engine run_experiments.jl
```

Outputs:
- [summary.csv](results/summary.csv)
- [fig_liquidity_feedback.svg](results/fig_liquidity_feedback.svg)

## Results & Mechanism Interpretation

| Experiment | Case | Term. | $t_{\text{end}}$ | Peak $G$ | Cum. Sales | Min $P$ | Cash Exhaust $t$ | $\Delta E$ | Equity Res. |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `cash_buffer` | `X0=0, r=0` | horizon | 20.00 | 1,346.81 | 99.30 | 61.97 | none | -1,764.15 | 5.31e-02 |
| `cash_buffer` | `X0=500, r=0` | horizon | 20.00 | 450.00 | 0.00 | 95.00 | none | +475.11 | 4.21e-12 |
| `cash_buffer` | `X0=1500, r=0` | horizon | 20.00 | 450.00 | 0.00 | 95.00 | none | +475.11 | 6.25e-13 |
| `reserve_floor` | `Xmin=0` | shortfall | 5.12 | 450.00 | 0.00 | 95.00 | 5.119 | -626.22 | 6.00e-03 |
| `reserve_floor` | `Xmin=500` | shortfall | 5.14 | 450.00 | 0.04 | 95.00 | 5.135 | -629.98 | 6.01e-03 |
| `reserve_floor` | `Xmin=1000` | shortfall | 8.06 | 1,109.71 | 54.78 | 76.88 | 8.055 | -2,462.11 | 1.15e-02 |
| `financing_rate` | `r=0.00` | horizon | 20.00 | 450.00 | 0.00 | 95.00 | none | +475.11 | 2.73e-12 |
| `financing_rate` | `r=0.03` | shortfall | 2.64 | 450.00 | 0.00 | 95.00 | 2.638 | -530.82 | 9.01e-03 |
| `financing_rate` | `r=0.08` | shortfall | 1.09 | 450.00 | 0.12 | 95.00 | 1.090 | -704.14 | 1.61e-02 |
| `market_impact` | `lam=0.03` | shortfall | 4.47 | 2,946.60 | 2.47 | 95.00 | 4.474 | -1,537.21 | 5.49e-03 |
| `market_impact` | `lam=0.06` | shortfall | 4.48 | 2,946.60 | 2.60 | 95.00 | 4.477 | -1,597.93 | 5.49e-03 |
| `market_impact` | `lam=0.15` | shortfall | 4.49 | 2,946.60 | 3.08 | 95.00 | 4.486 | -1,832.39 | 5.50e-03 |
| `heterogeneity` | all `X0=1200` | horizon | 20.00 | 2,946.60 | 0.00 | 95.00 | none | +5,226.17 | 6.93e-12 |
| `heterogeneity` | `fund_1 X0=0` | horizon | 20.00 | 2,946.60 | 15.02 | 95.00 | none | +5,092.19 | 8.04e-04 |

Key takeaways:
1. **Cash buffer threshold effect**: An initial shortfall of 450 creates a fire-sale collapse when `X0 = 0` (`min P = 61.97`, `cum_sales = 99.30`, `ΔE = -1,764.15`), whereas `X0 = 500` completely prevents forced selling (`cum_sales = 0`, `ΔE = +475.11`).
2. **Reserve-floor / liquidity-hoarding tradeoff**: At `X0 = 1200, r = 0.02`, raising `Xmin` from `0` to `1000` forces the fund to liquidate `54.78` units instead of deploying cash, crashing `P` to `76.88` and nearly quadrupling equity loss (`-626.22` → `-2,462.11`) even though cash lasts longer (`5.12` → `8.06`).
3. **Interest-rate cash drain**: Raising `r` from `0.03` to `0.08` accelerates `cash_payment_shortfall` from `t = 2.638` to `t = 1.090`, leaving an uncured shortfall `G = 159.78` and deepening equity loss (`-530.82` → `-704.14`).
4. **Market impact amplification**: Increasing `λ` from `0.03` to `0.15` across 10 buffered funds raises cumulative sales (`2.47` → `3.08`) and worsens total equity loss (`-1,537.21` → `-1,832.39`).
5. **Heterogeneous spillover**: Removing only `fund_1`'s cash buffer triggers `15.02` units of selling, depressing the shared market price by `max|ΔP| = 0.4683` and cutting total system equity gain by `133.98`. (`fund_2` holds sufficient buffer here, so `max|ΔN2| = 0.0000`.)
