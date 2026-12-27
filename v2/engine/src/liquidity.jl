# Liquidity feedback mechanism (V01-D): cash buffer allocation between
# cash-funded debt repayment and forced asset liquidation.

"""
    build_cash_buffer_liquidity(; name, Xmin = 0.0, kappa_c = 1.0,
                                  kappa_x = 1.0, p_min = 1e-6) -> System

Algebraic liquidity-feedback subsystem mapping funding shortfall `G(t)`,
cash balance `X(t)`, holdings `N(t)`, and price `P(t)` into cash repayment
`mc(t)`, forced asset sales `q(t)`, and total principal repayment `m(t)`:

    Xa = max(X - Xmin, 0)                  # cash available above reserve floor
    mc = min(kappa_c * G, kappa_x * Xa)    # cash-funded debt repayment rate
    q  = max(kappa_c * G - mc, 0) / P      # forced sale rate (if N > 0 & P >= p_min)
    m  = mc + P * q                        # total principal repayment rate

Units (consistent with model time `t`):
- `Xmin` [currency]: minimum cash reserve buffer (`Xmin >= 0`)
- `kappa_c` [1/time]: target funding-shortfall curing intensity (`kappa_c >= 0`)
- `kappa_x` [1/time]: available-cash deployment intensity (`kappa_x >= 0`)
- `p_min` [currency/unit]: strictly positive price validity guard (`p_min > 0`)

Behavioral assumptions & boundary behavior:
- Pecking order: the entity deploys excess cash above `Xmin` before selling
  securities to meet funding shortfall `G`.
- Base closure assumes zero new borrowing (`b = 0`) and zero transaction fees
  (`c = 0`). Plugged into `build_cash_portfolio`:
      D(N) = -q,  D(B) = -mc - P * q,  D(X) = -mc - interest
- Degenerates identically to the original liquidation model when `X0 = 0`,
  `Xmin = 0` (or `kappa_x = 0`), `r = 0`, `b = 0`, `c = 0`.
"""
function build_cash_buffer_liquidity(;
    name::Symbol,
    Xmin::Float64 = 0.0,
    kappa_c::Float64 = 1.0,
    kappa_x::Float64 = 1.0,
    p_min::Float64 = 1e-6,
)
    Xmin >= 0.0 || throw(ArgumentError("Xmin must be non-negative"))
    kappa_c >= 0.0 || throw(ArgumentError("kappa_c must be non-negative"))
    kappa_x >= 0.0 || throw(ArgumentError("kappa_x must be non-negative"))
    p_min > 0.0 || throw(ArgumentError("p_min must be strictly positive"))

    @variables P(t) N(t) X(t) G(t) Xa(t) mc(t) q(t) m(t)
    @parameters Xmin_p = Xmin kappa_c_p = kappa_c kappa_x_p = kappa_x p_min_p = p_min
    safe_P = ifelse(P >= p_min_p, P, p_min_p)
    eqs = [
        Xa ~ max(X - Xmin_p, 0.0),
        mc ~ min(kappa_c_p * G, kappa_x_p * Xa),
        q ~ ifelse((N > 0.0) & (P >= p_min_p), max(kappa_c_p * G - mc, 0.0) / safe_P, 0.0),
        m ~ mc + P * q,
    ]
    return System(
        eqs,
        t,
        [P, N, X, G, Xa, mc, q, m],
        [Xmin_p, kappa_c_p, kappa_x_p, p_min_p];
        name = name,
    )
end
