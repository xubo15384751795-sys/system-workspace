#!/usr/bin/env julia
# Minimal runnable example for VerityEngine:
#   1. Build uncompiled shared-market system and compile with mtkcompile
#   2. Inspect sparse structural Jacobian (no dense matrix allocation)
#   3. Solve baseline trajectory with explicit balance-sheet accounting
#   4. Locally replace fund_1's funding mechanism and measure systemic spillover

using VerityEngine

function main()
    n = 10
    funds = default_fund_specs(n)
    market_spec = MarketSpec(P_star = 100.0, P0 = 95.0, eta = 0.15, lam = 0.6 / n, p_floor = 1.0)

    baseline_model = compose_financial_system(funds; market_spec = market_spec, include_accounting = true)
    jac = analyze_structural_jacobian(baseline_model)
    price_idx = findfirst(isequal(baseline_model.market.P), jac.unknowns)
    expected_nnz = 8 * n + 1
    baseline = solve_financial_system(baseline_model)

    println("=== VerityEngine Minimal Example (n = $n funds, accounting attached) ===")
    println("Compilation: $(baseline_model.raw_equations) eq / $(baseline_model.raw_unknowns) unk -> " *
            "$(baseline_model.compiled_unknowns) states / $(baseline_model.compiled_observed) observed")
    println("Structural Jacobian: $(jac.nnz) / $(jac.total_entries) " *
            "($(round(100 * jac.density; digits = 2))%, price_row_nnz=$(jac.row_nnz[price_idx]), " *
            "matches shared-market 8n+1 = $(jac.nnz == expected_nnz))")
    println("Baseline: termination=$(baseline.termination_reason) (retcode=$(baseline.retcode), t_end=$(round(baseline.t_end; digits = 3))), " *
            "final P=$(round(Float64(baseline.sol[baseline_model.market.P][end]); digits = 6)), " *
            "min P=$(round(minimum(Float64.(baseline.sol[baseline_model.market.P])); digits = 6))")

    # Local replacement: swap ONLY fund_1 to excess-debt-surcharged haircut
    builders = vcat([build_funding_surcharged], fill(build_funding, n - 1))
    replaced_model = compose_financial_system(
        funds;
        market_spec = market_spec,
        funding_builders = builders,
        include_accounting = true,
    )
    replaced = solve_financial_system(replaced_model)

    sol_b, sol_r = baseline.sol, replaced.sol
    m_b, m_r = baseline_model.market, replaced_model.market
    f1_b, f1_r = baseline_model.funds[1], replaced_model.funds[1]
    f2_b, f2_r = baseline_model.funds[2], replaced_model.funds[2]

    max_dP = maximum(abs.(sol_r[m_r.P] .- sol_b[m_b.P]))
    max_dN1 = maximum(abs.(sol_r[f1_r.portfolio.N] .- sol_b[f1_b.portfolio.N]))
    max_dN2 = maximum(abs.(sol_r[f2_r.portfolio.N] .- sol_b[f2_b.portfolio.N]))

    println("Local replacement (fund_1 only): " *
            "G1(0) $(round(Float64(sol_b[f1_b.funding.G][1]); digits = 2)) -> " *
            "$(round(Float64(sol_r[f1_r.funding.G][1]); digits = 2)), " *
            "final P=$(round(Float64(sol_r[m_r.P][end]); digits = 6)), " *
            "max|dP|=$(round(max_dP; digits = 6)), " *
            "max|dN1|=$(round(max_dN1; digits = 6)), " *
            "max|dN2|=$(round(max_dN2; digits = 6))")
end

main()
