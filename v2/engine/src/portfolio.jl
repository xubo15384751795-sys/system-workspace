# Portfolio mechanisms (S02):
# - `build_portfolio`: simplified liquidation-only model (no cash, interest, or fees)
# - `build_cash_portfolio`: cash-interest stock-flow balance sheet (N, B, X)

"""
    build_portfolio(; name, kappa = 1.0, N0 = 100.0, B0 = 9000.0) -> System

Independent ModelingToolkit Portfolio subsystem with dynamic states `N(t)` (asset
units) and `B(t)` (debt), driven by market price `P(t)` and funding shortfall `G(t)`.

Simplified assumption: sale proceeds go entirely to debt repayment (`D(B) = -P * q`),
with no cash account, interest payment, or transaction fees.
"""
function build_portfolio(;
    name::Symbol,
    kappa::Float64 = 1.0,
    N0::Float64 = 100.0,
    B0::Float64 = 9000.0,
)
    @variables P(t) G(t) q(t) N(t) = N0 B(t) = B0
    @parameters kappa_p = kappa
    eqs = [
        q ~ ifelse((N > 0.0) & (G > 0.0), kappa_p * G / P, 0.0),
        D(N) ~ -q,
        D(B) ~ -P * q,
    ]
    return System(eqs, t, [P, G, q, N, B], [kappa_p]; name = name)
end

"""
    build_cash_portfolio(; name, N0 = 100.0, B0 = 9000.0, X0 = 0.0) -> System

Cash-interest stock-flow Portfolio subsystem with three dynamic states (stocks):
- `N(t)` [units]: risky security holdings (`N >= 0`)
- `B(t)` [currency]: outstanding debt principal (`B >= 0`)
- `X(t)` [currency]: cash balance (`X >= 0` feasible)

And flow interface variables (rates per unit of model time `t`):
- `P(t)` [currency/unit]: security market price
- `q(t)` [units/time]: security sale rate
- `b(t)` [currency/time]: new borrowing rate
- `m(t)` [currency/time]: principal repayment rate
- `c(t)` [currency/time]: transaction fee rate
- `interest(t)` [currency/time]: cash-paid interest flow **supplied externally**
  (bound to `funding.cost` inside `build_cash_fund`, so there is only a single
  financing rate parameter `funding.r_p` per financial entity)

Model equations:
    D(N) = -q
    D(B) = b - m
    D(X) = P * q + b - m - interest - c

Combined with `build_accounting`, equity `E = P * N + X - B` satisfies:
    D(E) = N * D(P) - interest - c
"""
function build_cash_portfolio(;
    name::Symbol,
    N0::Float64 = 100.0,
    B0::Float64 = 9000.0,
    X0::Float64 = 0.0,
)
    @variables P(t) q(t) b(t) m(t) c(t) interest(t) N(t) = N0 B(t) = B0 X(t) = X0
    eqs = [
        D(N) ~ -q,
        D(B) ~ b - m,
        D(X) ~ P * q + b - m - interest - c,
    ]
    return System(eqs, t, [P, q, b, m, c, interest, N, B, X], []; name = name)
end
