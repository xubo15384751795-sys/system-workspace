#!/usr/bin/env julia
# Runnable example for V01-C (Financial Stocks and Flows):
#   1. Combined cash-interest entity with moving price, sales, borrowing,
#      principal repayment, interest, and transaction fees (integral identity check)
#   2. Cash-exhaustion boundary termination under cash-paid interest
#   3. Degenerate limit (b=0, m=Pq, r=0, c=0, X0=0) vs original shared_market

using ModelingToolkit
using OrdinaryDiffEq
using VerityEngine

function main()
    println("=== VerityEngine V01-C: Financial Stocks and Flows ===")

    # 1. Combined flows with linear price drift P(t) = 100 - 2t
    spec = CashFundSpec(:entity, 0.12, 1.0, 0.05, 100.0, 8000.0, 1500.0)
    entity = build_cash_fund(name = :entity, spec = spec)
    raw = compose(
        System(
            [
                entity.P ~ 100.0 - 2.0 * t,
                entity.q ~ 2.0,
                entity.b ~ 100.0,
                entity.m ~ 150.0,
                entity.c ~ 10.0,
            ],
            t;
            name = :combined_flows,
        ),
        entity,
    )
    compiled = mtkcompile(raw)
    res = solve_cash_entity(compiled, entity; tspan = (0.0, 2.0), saveat = 0.05)

    ts = res.sol.t
    N_v = Float64.(res.sol[entity.portfolio.N])
    B_v = Float64.(res.sol[entity.portfolio.B])
    X_v = Float64.(res.sol[entity.portfolio.X])
    E_v = Float64.(res.sol[entity.accounting.E])
    rhs_v = N_v .* (-2.0) .- spec.r .* B_v .- 10.0
    trap_dE = sum(0.5 * (rhs_v[k] + rhs_v[k + 1]) * (ts[k + 1] - ts[k]) for k in 1:(length(ts) - 1))

    println("1) Combined flows: termination=$(res.termination_reason), t_end=$(round(res.t_end; digits = 4))")
    println("   N(end)=$(round(N_v[end]; digits = 4)), B(end)=$(round(B_v[end]; digits = 4)), " *
            "X(end)=$(round(X_v[end]; digits = 4)), E(end)=$(round(E_v[end]; digits = 4))")
    println("   Equity change: dE=$(round(E_v[end] - E_v[1]; digits = 6)), " *
            "integral(N*dP - r*B - c)=$(round(trap_dE; digits = 6)), " *
            "diff=$(round(abs((E_v[end] - E_v[1]) - trap_dE); digits = 8))")
    println("   Boundaries: $(res.boundaries)")

    # 2. Cash-exhaustion boundary under pure cash-paid interest
    drain_spec = CashFundSpec(:drain, 0.12, 1.0, 0.10, 100.0, 5000.0, 600.0)
    drain = build_cash_fund(name = :drain, spec = drain_spec)
    drain_sys = mtkcompile(
        compose(
            System([drain.P ~ 100.0, drain.q ~ 0.0, drain.b ~ 0.0, drain.m ~ 0.0, drain.c ~ 0.0], t; name = :drain_demo),
            drain,
        ),
    )
    drain_res = solve_cash_entity(drain_sys, drain; tspan = (0.0, 5.0))
    println("2) Cash-drain demo: termination=$(drain_res.termination_reason), " *
            "t_end=$(round(drain_res.t_end; digits = 6)) (analytical X=0 at t=$(600.0 / (0.10 * 5000.0)))")

    # 3. Degenerate limit on n = 10 shared market
    n = 10
    base_funds = default_fund_specs(n)
    cash_funds = [CashFundSpec(f.name, f.h, f.kappa, 0.0, f.N0, f.B0, 0.0) for f in base_funds]
    ms = MarketSpec(P_star = 100.0, P0 = 95.0, eta = 0.15, lam = 0.6 / n, p_floor = 1.0)

    m_orig = compose_financial_system(base_funds; market_spec = ms)
    s_orig = solve_financial_system(m_orig)

    m_cash_raw = build_cash_shared_market(cash_funds; market_spec = ms)
    m_cash = mtkcompile(m_cash_raw)
    s_cash = solve(ODEProblem(m_cash, [], (0.0, 30.0)), Tsit5(); reltol = 1e-9, abstol = 1e-11, saveat = 0.1)

    max_dP = maximum(abs.(Float64.(s_cash[m_cash_raw.market.P]) .- Float64.(s_orig.sol[m_orig.market.P])))
    max_dN1 = maximum(abs.(Float64.(s_cash[m_cash_raw.fund_1.portfolio.N]) .- Float64.(s_orig.sol[m_orig.funds[1].portfolio.N])))
    max_dB1 = maximum(abs.(Float64.(s_cash[m_cash_raw.fund_1.portfolio.B]) .- Float64.(s_orig.sol[m_orig.funds[1].portfolio.B])))
    max_X1 = maximum(abs.(Float64.(s_cash[m_cash_raw.fund_1.portfolio.X])))
    println("3) Degenerate reduction (n=$n): states $(m_orig.compiled_unknowns) -> $(length(unknowns(m_cash))), " *
            "max|X1|=$(max_X1), max|dP|=$(max_dP), max|dN1|=$(max_dN1), max|dB1|=$(max_dB1)")
end

main()
