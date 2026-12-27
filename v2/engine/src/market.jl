# Market subsystem (S03): shared price dynamics under mean reversion and liquidation impact.

"""
    MarketSpec(; P_star = 100.0, P0 = 95.0, eta = 0.15, lam = 0.06, p_floor = 1.0)

Parameter bundle for a shared market subsystem.
"""
Base.@kwdef struct MarketSpec
    P_star::Float64 = 100.0
    P0::Float64 = 95.0
    eta::Float64 = 0.15
    lam::Float64 = 0.06
    p_floor::Float64 = 1.0
end

"""
    build_market(; name = :market, spec = MarketSpec()) -> System

Independent ModelingToolkit Market subsystem with dynamic state `P(t)` and
aggregate liquidation input `q_total(t)`:

    D(P) = eta * (P_star - P) - lam * q_total
"""
function build_market(; name::Symbol = :market, spec::MarketSpec = MarketSpec())
    @variables P(t) = spec.P0 q_total(t)
    @parameters P_star_p = spec.P_star eta_p = spec.eta lam_p = spec.lam
    eqs = [
        D(P) ~ eta_p * (P_star_p - P) - lam_p * q_total,
    ]
    return System(eqs, t, [P, q_total], [P_star_p, eta_p, lam_p]; name = name)
end
