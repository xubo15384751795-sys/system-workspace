# Funding mechanisms (S01): collateral value, borrowing capacity, observed
# funding cost, and funding shortfall under linear or excess-debt-surcharged haircuts.

"""
    build_funding(; name, h = 0.12, r = 0.035) -> System

Independent ModelingToolkit Funding subsystem with constant collateral haircut
`h` and borrowing rate `r`.

Equations:
    C    = P * N
    F    = max((1 - h) * C, 0)   # non-negative borrowing capacity constraint
    cost = r * B                 # observed flow rate only (not coupled to D(B) or D(X))
    G    = max(B - F, 0)         # funding shortfall

Note: `cost` is currently an algebraic observable; it does not enter debt
capitalization (`D(B)`) or cash drain (`D(X)`) in the simplified liquidation model.
"""
function _validate_funding_params(h::Float64, r::Float64; ell0::Float64 = 0.0, beta::Float64 = 0.0)
    (isfinite(h) && 0.0 <= h <= 1.0) ||
        throw(ArgumentError("Collateral haircut h must be finite and in [0, 1]"))
    (isfinite(r) && r >= 0.0) ||
        throw(ArgumentError("Financing rate r must be finite and non-negative"))
    (isfinite(ell0) && ell0 >= 0.0) ||
        throw(ArgumentError("Target leverage threshold ell0 must be finite and non-negative"))
    (isfinite(beta) && beta >= 0.0) ||
        throw(ArgumentError("Surcharge coefficient beta must be finite and non-negative"))
    return nothing
end

function build_funding(; name::Symbol, h::Float64 = 0.12, r::Float64 = 0.035)
    _validate_funding_params(h, r)
    @variables P(t) N(t) B(t) C(t) F(t) cost(t) G(t)
    @parameters h_p = h r_p = r
    eqs = [
        C ~ P * N,
        F ~ max((1.0 - h_p) * C, 0.0),
        cost ~ r_p * B,
        G ~ max(B - F, 0.0),
    ]
    return System(eqs, t, [P, N, B, C, F, cost, G], [h_p, r_p]; name = name)
end

"""
    build_funding_surcharged(; name, h = 0.12, r = 0.035, ell0 = 0.80, beta = 0.25,
                             clamp_nonnegative = true) -> System

Alternative Funding subsystem adding an excess-debt haircut surcharge above
target loan-to-collateral ratio `ell0`:

    S    = beta * max(B - ell0 * C, 0)
    F    = max((1 - h) * C - S, 0)   # if clamp_nonnegative = true (default)
    F    = (1 - h) * C - S           # if clamp_nonnegative = false (legacy E07 parity)
    cost = r * B                     # observed flow rate only (not coupled to D(B) or D(X))
    G    = max(B - F, 0)

Design notes:
- For positive collateral (`C > 0`), `S = beta * max(B - ell0 * C, 0)` is
  algebraically equivalent to `beta * max(B / C - ell0, 0) * C` while removing
  division and any epsilon guard on `C`.
- Clamping `F` with `max(..., 0)` is an explicit financial feasibility
  constraint (borrowing capacity cannot become negative). In the original E07
  replacement run, unclamped `F` drops to `-271.22` at `t = 30.0` (219/301 grid
  points negative); setting `clamp_nonnegative = false` reproduces E07 exactly,
  while the default `true` enforces economic feasibility.
- Drop-in replacement for `build_funding` on any individual fund namespace.
"""
function build_funding_surcharged(;
    name::Symbol,
    h::Float64 = 0.12,
    r::Float64 = 0.035,
    ell0::Float64 = 0.80,
    beta::Float64 = 0.25,
    clamp_nonnegative::Bool = true,
)
    _validate_funding_params(h, r; ell0 = ell0, beta = beta)
    @variables P(t) N(t) B(t) C(t) F(t) cost(t) G(t)
    @parameters h_p = h r_p = r ell0_p = ell0 beta_p = beta
    surcharge = beta_p * max(B - ell0_p * C, 0.0)
    raw_F = (1.0 - h_p) * C - surcharge
    eqs = [
        C ~ P * N,
        F ~ (clamp_nonnegative ? max(raw_F, 0.0) : raw_F),
        cost ~ r_p * B,
        G ~ max(B - F, 0.0),
    ]
    return System(eqs, t, [P, N, B, C, F, cost, G], [h_p, r_p, ell0_p, beta_p]; name = name)
end
