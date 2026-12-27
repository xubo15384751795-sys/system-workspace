using Test
using ModelingToolkit
using OrdinaryDiffEq
using VerityEngine

@testset "VerityEngine V01 / V01-B" begin
    @testset "Standalone subsystems match analytical benchmarks (E07)" begin
        # S01 Funding: pure algebraic closure
        s01 = build_funding(name = :s01, h = 0.12, r = 0.035)
        s01_closed = compose(
            System([s01.P ~ 95.0, s01.N ~ 100.0, s01.B ~ 9000.0], t; name = :s01_standalone),
            s01,
        )
        s01_simp = mtkcompile(s01_closed)
        @test length(unknowns(s01_simp)) == 0
        @test length(observed(s01_simp)) == 7
        sol1 = solve(ODEProblem(s01_simp, [], (0.0, 0.0)), Tsit5())
        @test isapprox(Float64(sol1[s01.C][1]), 9500.0; atol = 1e-10)
        @test isapprox(Float64(sol1[s01.F][1]), 8360.0; atol = 1e-10)
        @test isapprox(Float64(sol1[s01.cost][1]), 315.0; atol = 1e-10)
        @test isapprox(Float64(sol1[s01.G][1]), 640.0; atol = 1e-10)

        # S02 Portfolio: exogenous P and G
        s02 = build_portfolio(name = :s02, kappa = 1.0, N0 = 100.0, B0 = 9000.0)
        s02_closed = compose(
            System([s02.P ~ 95.0, s02.G ~ 640.0], t; name = :s02_standalone),
            s02,
        )
        s02_simp = mtkcompile(s02_closed)
        @test length(unknowns(s02_simp)) == 2
        sol2 = solve(ODEProblem(s02_simp, [], (0.0, 2.0)), Tsit5(); reltol = 1e-9, abstol = 1e-11)
        q_c = 1.0 * 640.0 / 95.0
        @test isapprox(Float64(sol2[s02.N][end]), 100.0 - q_c * 2.0; atol = 1e-9)
        @test isapprox(Float64(sol2[s02.B][end]), 9000.0 - 95.0 * q_c * 2.0; atol = 1e-8)

        # S03 Market: exogenous q_total
        s03 = build_market(name = :s03, spec = MarketSpec(P_star = 100.0, P0 = 95.0, eta = 0.15, lam = 0.06))
        s03_closed = compose(
            System([s03.q_total ~ 10.0], t; name = :s03_standalone),
            s03,
        )
        s03_simp = mtkcompile(s03_closed)
        @test length(unknowns(s03_simp)) == 1
        sol3 = solve(ODEProblem(s03_simp, [], (0.0, 10.0)), Tsit5(); reltol = 1e-9, abstol = 1e-11)
        p_eq = 100.0 - (0.06 / 0.15) * 10.0
        an_P = p_eq + (95.0 - p_eq) * exp(-0.15 * 10.0)
        @test isapprox(Float64(sol3[s03.P][end]), an_P; atol = 1e-8)
    end

    @testset "Accounting identities and feasible-domain leverage" begin
        # Solvent case (E > 0)
        acc = build_accounting(name = :acc)
        closed_ok = compose(
            System([acc.P ~ 95.0, acc.N ~ 100.0, acc.X ~ 500.0, acc.B ~ 9000.0], t; name = :acc_ok),
            acc,
        )
        simp_ok = mtkcompile(closed_ok)
        @test length(unknowns(simp_ok)) == 0
        sol_ok = solve(ODEProblem(simp_ok, [], (0.0, 0.0)), Tsit5())
        @test isapprox(Float64(sol_ok[acc.V][1]), 9500.0; atol = 1e-10)
        @test isapprox(Float64(sol_ok[acc.A][1]), 10000.0; atol = 1e-10)
        @test isapprox(Float64(sol_ok[acc.E][1]), 1000.0; atol = 1e-10)
        @test isapprox(Float64(sol_ok[acc.L][1]), 10.0; atol = 1e-10)

        # Insolvent / zero-equity boundary (E <= 0 => L is NaN)
        for p_val in (90.0, 80.0)
            acc_b = build_accounting(name = :acc_b)
            closed_b = compose(
                System([acc_b.P ~ p_val, acc_b.N ~ 100.0, acc_b.X ~ 0.0, acc_b.B ~ 9000.0], t; name = :acc_bad),
                acc_b,
            )
            simp_b = mtkcompile(closed_b)
            sol_b = solve(ODEProblem(simp_b, [], (0.0, 0.0)), Tsit5())
            @test isnan(Float64(sol_b[acc_b.L][1]))
        end
    end

    @testset "Surcharged funding: excess-debt equivalence and non-negative capacity boundary" begin
        eval_surcharged = (P_val, N_val, B_val) -> begin
            s = build_funding_surcharged(name = :sf, h = 0.12, r = 0.035, ell0 = 0.80, beta = 0.25)
            closed = compose(
                System([s.P ~ P_val, s.N ~ N_val, s.B ~ B_val], t; name = :sf_test),
                s,
            )
            sol = solve(ODEProblem(mtkcompile(closed), [], (0.0, 0.0)), Tsit5())
            (C = Float64(sol[s.C][1]), F = Float64(sol[s.F][1]), G = Float64(sol[s.G][1]))
        end

        # Worked example: C = 100, B = 90, h = 0.12, ell0 = 0.80, beta = 0.25 => S = 2.5, F = 85.5, G = 4.5
        r_mid = eval_surcharged(1.0, 100.0, 90.0)
        @test isapprox(r_mid.C, 100.0; atol = 1e-10)
        @test isapprox(r_mid.F, 85.5; atol = 1e-10)
        @test isapprox(r_mid.G, 4.5; atol = 1e-10)

        # Surcharge exceeds base capacity: F clamped to 0, G = B
        r_clamp = eval_surcharged(1.0, 100.0, 500.0)
        @test isapprox(r_clamp.F, 0.0; atol = 1e-10)
        @test isapprox(r_clamp.G, 500.0; atol = 1e-10)

        # Zero collateral boundary (no division-by-zero / epsilon artifact)
        r_zero = eval_surcharged(0.0, 100.0, 100.0)
        @test isapprox(r_zero.C, 0.0; atol = 1e-10)
        @test isapprox(r_zero.F, 0.0; atol = 1e-10)
        @test isapprox(r_zero.G, 100.0; atol = 1e-10)
    end

    @testset "Uncompiled build_shared_market and accounting dE/dt = N * dP/dt theorem" begin
        funds = default_fund_specs(3)
        raw = build_shared_market(funds; include_accounting = true)
        @test length(equations(raw)) > 0
        @test length(unknowns(raw)) > 0

        # Compile separately and verify dynamic state count stays 2n + 1
        compiled_direct = mtkcompile(raw)
        @test length(unknowns(compiled_direct)) == 2 * length(funds) + 1

        # Compare trajectories with vs without accounting: identical P, N, B
        m_base = compose_financial_system(funds)
        m_acc = compose_financial_system(funds; include_accounting = true)
        sim_base = solve_financial_system(m_base)
        sim_acc = solve_financial_system(m_acc)

        @test m_acc.compiled_unknowns == m_base.compiled_unknowns
        @test isapprox(Float64(sim_acc.sol[m_acc.market.P][end]), Float64(sim_base.sol[m_base.market.P][end]); atol = 1e-10)

        # Verify balance-sheet identity and dE/dt = N * dP/dt along trajectory
        f1 = m_acc.funds[1]
        ts = sim_acc.sol.t
        P_v = Float64.(sim_acc.sol[m_acc.market.P])
        N_v = Float64.(sim_acc.sol[f1.portfolio.N])
        B_v = Float64.(sim_acc.sol[f1.portfolio.B])
        A_v = Float64.(sim_acc.sol[f1.accounting.A])
        E_v = Float64.(sim_acc.sol[f1.accounting.E])
        L_v = Float64.(sim_acc.sol[f1.accounting.L])

        @test all(isapprox.(A_v, P_v .* N_v; atol = 1e-9))
        @test all(isapprox.(E_v, A_v .- B_v; atol = 1e-9))
        for k in eachindex(E_v)
            if E_v[k] > 0.0
                @test isapprox(L_v[k], A_v[k] / E_v[k]; atol = 1e-10)
            else
                @test isnan(L_v[k])
            end
        end

        # Verify dE/dt = N * dP/dt on smooth interior points (excluding the N -> 0 liquidation kink)
        max_smooth_res = 0.0
        for k in 2:(length(ts) - 1)
            if N_v[k - 1] > 1.0 && N_v[k + 1] > 1.0
                dt = ts[k + 1] - ts[k - 1]
                dE_dt = (E_v[k + 1] - E_v[k - 1]) / dt
                dP_dt = (P_v[k + 1] - P_v[k - 1]) / dt
                max_smooth_res = max(max_smooth_res, abs(dE_dt - N_v[k] * dP_dt))
            end
        end
        @test max_smooth_res < 1e-1
        # Integral check across the entire trajectory (including the N -> 0 kink):
        # ΔE ≈ trapezoidal ∫ N dP over [t_{k-1}, t_{k+1}]
        exact_rhs_res = 0.0
        for k in 2:(length(ts) - 1)
            dE_trap = 0.5 * (N_v[k - 1] + N_v[k]) * (P_v[k] - P_v[k - 1]) +
                      0.5 * (N_v[k] + N_v[k + 1]) * (P_v[k + 1] - P_v[k])
            exact_rhs_res = max(exact_rhs_res, abs((E_v[k + 1] - E_v[k - 1]) - dE_trap))
        end
        @test exact_rhs_res < 1e-2
    end

    @testset "Multi-agent composition, structural Jacobian, and E07 parity (n = 1, 10, 100)" begin
        # E07 reference values from MechanismLab/results/numerical/modelingtoolkit_e07.json
        # and reference_e07.json
        expected = Dict(
            1 => (
                raw_eq = 16, raw_unk = 20, states = 3, obs = 13, nnz = 9,
                final_P = 98.21667614172053, min_P = 61.96605853252138,
                final_B1 = 1264.149762011507,
            ),
            10 => (
                raw_eq = 142, raw_unk = 164, states = 21, obs = 121, nnz = 81,
                final_P = 97.86239456868681, min_P = 59.30318841589855,
                final_B1 = 1342.6340414467554,
            ),
            100 => (
                raw_eq = 1402, raw_unk = 1604, states = 201, obs = 1201, nnz = 801,
                final_P = 97.92203069095112, min_P = 58.48560437882222,
                final_B1 = 1398.625851850286,
            ),
        )

        for n in (1, 10, 100)
            exp = expected[n]
            funds = default_fund_specs(n)
            model = compose_financial_system(funds)
            @test model.raw_equations == exp.raw_eq
            @test model.raw_unknowns == exp.raw_unk
            @test model.compiled_unknowns == exp.states
            @test model.compiled_observed == exp.obs

            jac = analyze_structural_jacobian(model)
            @test jac.rows == 2 * n + 1
            @test jac.cols == 2 * n + 1
            @test jac.nnz == exp.nnz
            @test jac.nnz == 8 * n + 1  # shared-market-specific theoretical sparsity
            @test length(jac.row_indices) == jac.nnz
            @test length(jac.col_indices) == jac.nnz

            price_idx = findfirst(isequal(model.market.P), jac.unknowns)
            @test price_idx !== nothing
            @test jac.row_nnz[price_idx] == 2 * n + 1
            fund_row_nnz = [jac.row_nnz[i] for i in eachindex(jac.row_nnz) if i != price_idx]
            @test maximum(fund_row_nnz) == 3

            sim = solve_financial_system(model)
            @test sim.termination_reason == "horizon"
            @test isapprox(sim.t_end, 30.0; atol = 1e-9)
            @test length(sim.sol.t) == 301
            P_vec = Float64.(sim.sol[model.market.P])
            @test isapprox(P_vec[end], exp.final_P; atol = 1e-5)
            @test isapprox(minimum(P_vec), exp.min_P; atol = 1e-5)
            @test isapprox(Float64(sim.sol[model.funds[1].portfolio.B][end]), exp.final_B1; atol = 1e-4)
        end
    end

    @testset "Local funding replacement: E07 parity (unclamped) vs non-negative feasibility (default)" begin
        n = 10
        funds = default_fund_specs(n)
        base_model = compose_financial_system(funds)
        base_sim = solve_financial_system(base_model)

        # 1) Exact E07 parity using division-free surcharge with clamp_nonnegative = false
        unclamped_builder = (; kwargs...) -> build_funding_surcharged(; kwargs..., clamp_nonnegative = false)
        builders_e07 = vcat([unclamped_builder], fill(build_funding, n - 1))
        rep_e07_model = compose_financial_system(funds; funding_builders = builders_e07)
        rep_e07_sim = solve_financial_system(rep_e07_model)

        sb, sr = base_sim.sol, rep_e07_sim.sol
        mb, mr = base_model.market, rep_e07_model.market
        f1b, f1r = base_model.funds[1], rep_e07_model.funds[1]
        f2b, f2r = base_model.funds[2], rep_e07_model.funds[2]

        @test isapprox(Float64(sb[f1b.funding.F][1]), 8550.0; atol = 1e-9)
        @test isapprox(Float64(sr[f1r.funding.F][1]), 8200.0; atol = 1e-9)
        @test isapprox(Float64(sb[f1b.funding.G][1]), 450.0; atol = 1e-9)
        @test isapprox(Float64(sr[f1r.funding.G][1]), 800.0; atol = 1e-9)
        @test isapprox(Float64(sr[mr.P][end]), 98.05042972290062; atol = 1e-5)
        @test minimum(Float64.(sr[f1r.funding.F])) < 0.0  # legacy E07 allows negative F

        max_dP = maximum(abs.(sr[mr.P] .- sb[mb.P]))
        max_dN1 = maximum(abs.(sr[f1r.portfolio.N] .- sb[f1b.portfolio.N]))
        max_dN2 = maximum(abs.(sr[f2r.portfolio.N] .- sb[f2b.portfolio.N]))
        max_dB1 = maximum(abs.(sr[f1r.portfolio.B] .- sb[f1b.portfolio.B]))
        max_dB2 = maximum(abs.(sr[f2r.portfolio.B] .- sb[f2b.portfolio.B]))

        @test isapprox(max_dP, 6.470281829223822; atol = 1e-4)
        @test isapprox(max_dN1, 23.894279713217042; atol = 1e-3)
        @test isapprox(max_dN2, 15.960205037257177; atol = 1e-3)
        @test isapprox(max_dB1, 1759.5764919153207; atol = 1e-2)
        @test isapprox(max_dB2, 835.2807181201847; atol = 1e-2)

        # 2) Default VerityEngine behavior enforces F >= 0 throughout the trajectory
        builders_feasible = vcat([build_funding_surcharged], fill(build_funding, n - 1))
        rep_feas_model = compose_financial_system(funds; funding_builders = builders_feasible)
        rep_feas_sim = solve_financial_system(rep_feas_model)
        @test rep_feas_sim.termination_reason == "horizon"
        @test minimum(Float64.(rep_feas_sim.sol[rep_feas_model.funds[1].funding.F])) >= 0.0
    end

    @testset "Termination classification and boundary validation" begin
        funds = default_fund_specs(1)
        # Extreme price impact forces market.P down to p_floor before t_max
        shock_market = MarketSpec(P_star = 100.0, P0 = 95.0, eta = 0.01, lam = 5.0, p_floor = 20.0)
        shock_model = compose_financial_system(funds; market_spec = shock_market)
        shock_sim = solve_financial_system(shock_model; tspan = (0.0, 30.0))

        @test shock_sim.termination_reason == "P_floor"
        @test shock_sim.t_end < 30.0
        @test isapprox(Float64(shock_sim.sol[shock_model.market.P][end]), 20.0; atol = 1e-4)

        # Tiny maxiters forces early solver abort — must report solver_failure, not horizon
        norm_model = compose_financial_system(funds)
        fail_sim = solve_financial_system(norm_model; tspan = (0.0, 30.0), maxiters = 2)
        @test fail_sim.termination_reason == "solver_failure"
        @test fail_sim.t_end < 30.0

        # Invalid initial price at/below p_floor throws ArgumentError
        bad_market = MarketSpec(P_star = 100.0, P0 = 10.0, eta = 0.15, lam = 0.6, p_floor = 10.0)
        bad_model = compose_financial_system(funds; market_spec = bad_market)
        @test_throws ArgumentError solve_financial_system(bad_model)
    end
end

@testset "VerityEngine V01-C: Financial Stocks and Flows" begin
    function run_exogenous_entity(spec::CashFundSpec; P_expr, q_expr, b_expr, m_expr, c_expr, tspan = (0.0, 2.0), saveat = 0.1, stop_on = (:cash_payment_shortfall, :equity_exhausted, :holding_exhausted, :debt_repaid))
        entity = build_cash_fund(name = spec.name, spec = spec)
        raw = compose(
            System(
                [
                    entity.P ~ P_expr,
                    entity.q ~ q_expr,
                    entity.b ~ b_expr,
                    entity.m ~ m_expr,
                    entity.c ~ c_expr,
                ],
                t;
                name = :exo_entity_test,
            ),
            entity,
        )
        compiled = mtkcompile(raw)
        res = solve_cash_entity(compiled, entity; tspan = tspan, saveat = saveat, stop_on = stop_on)
        return entity, compiled, res
    end

    @testset "1. Pure new borrowing: X and B rise equally, E unchanged" begin
        spec = CashFundSpec(:ent, 0.12, 1.0, 0.0, 100.0, 5000.0, 1000.0)
        ent, compiled, res = run_exogenous_entity(
            spec; P_expr = 100.0, q_expr = 0.0, b_expr = 250.0, m_expr = 0.0, c_expr = 0.0, tspan = (0.0, 2.0),
        )
        @test length(unknowns(compiled)) == 2  # B, X (MTK eliminates constant N with D(N)=0; no duplicate accounting states)
        @test res.termination_reason == "horizon"
        @test isapprox(Float64(res.sol[ent.portfolio.N][end]), 100.0; atol = 1e-10)
        @test isapprox(Float64(res.sol[ent.portfolio.B][end]), 5500.0; atol = 1e-9)
        @test isapprox(Float64(res.sol[ent.portfolio.X][end]), 1500.0; atol = 1e-9)
        @test all(isapprox.(Float64.(res.sol[ent.accounting.E]), 6000.0; atol = 1e-9))
    end

    @testset "2. Pure principal repayment: X and B fall equally, E unchanged" begin
        spec = CashFundSpec(:ent, 0.12, 1.0, 0.0, 100.0, 5000.0, 2000.0)
        ent, _, res = run_exogenous_entity(
            spec; P_expr = 100.0, q_expr = 0.0, b_expr = 0.0, m_expr = 400.0, c_expr = 0.0, tspan = (0.0, 2.0),
        )
        @test res.termination_reason == "horizon"
        @test isapprox(Float64(res.sol[ent.portfolio.B][end]), 4200.0; atol = 1e-9)
        @test isapprox(Float64(res.sol[ent.portfolio.X][end]), 1200.0; atol = 1e-9)
        @test all(isapprox.(Float64.(res.sol[ent.accounting.E]), 7000.0; atol = 1e-9))

        # Full repayment triggers debt_repaid boundary cleanly at B = 0
        spec_r = CashFundSpec(:rep, 0.12, 1.0, 0.0, 100.0, 500.0, 2000.0)
        ent_r, _, res_r = run_exogenous_entity(
            spec_r; P_expr = 100.0, q_expr = 0.0, b_expr = 0.0, m_expr = 250.0, c_expr = 0.0, tspan = (0.0, 5.0),
        )
        @test res_r.termination_reason == "debt_repaid"
        @test res_r.boundaries.debt_repaid
        @test isapprox(res_r.t_end, 2.0; atol = 1e-7)
        @test isapprox(Float64(res_r.sol[ent_r.portfolio.B][end]), 0.0; atol = 1e-7)
    end

    @testset "3. Asset sale at fixed price: securities convert to cash, E unchanged" begin
        spec = CashFundSpec(:ent, 0.12, 1.0, 0.0, 100.0, 5000.0, 500.0)
        ent, _, res = run_exogenous_entity(
            spec; P_expr = 95.0, q_expr = 5.0, b_expr = 0.0, m_expr = 0.0, c_expr = 0.0, tspan = (0.0, 3.0),
        )
        @test res.termination_reason == "horizon"
        @test isapprox(Float64(res.sol[ent.portfolio.N][end]), 85.0; atol = 1e-9)
        @test isapprox(Float64(res.sol[ent.portfolio.X][end]), 500.0 + 95.0 * 15.0; atol = 1e-8)
        @test all(isapprox.(Float64.(res.sol[ent.accounting.A]), 10000.0; atol = 1e-8))
        @test all(isapprox.(Float64.(res.sol[ent.accounting.E]), 5000.0; atol = 1e-8))
    end

    @testset "4. Cash-paid interest: X and E decrease, debt principal B unchanged" begin
        spec = CashFundSpec(:ent, 0.12, 1.0, 0.05, 100.0, 5000.0, 1000.0)
        ent, _, res = run_exogenous_entity(
            spec; P_expr = 100.0, q_expr = 0.0, b_expr = 0.0, m_expr = 0.0, c_expr = 0.0, tspan = (0.0, 2.0),
        )
        @test res.termination_reason == "horizon"
        @test all(isapprox.(Float64.(res.sol[ent.portfolio.B]), 5000.0; atol = 1e-9))
        @test isapprox(Float64(res.sol[ent.portfolio.X][end]), 1000.0 - 0.05 * 5000.0 * 2.0; atol = 1e-8)
        @test isapprox(Float64(res.sol[ent.accounting.E][end]), 6000.0 - 0.05 * 5000.0 * 2.0; atol = 1e-8)
        # funding.cost and portfolio.interest match identically
        @test all(isapprox.(Float64.(res.sol[ent.funding.cost]), Float64.(res.sol[ent.portfolio.interest]); atol = 1e-10))

        # Insufficient cash terminates cleanly at cash_payment_shortfall without modifying debt
        spec_d = CashFundSpec(:drn, 0.12, 1.0, 0.10, 100.0, 5000.0, 600.0)
        ent_d, _, res_d = run_exogenous_entity(
            spec_d; P_expr = 100.0, q_expr = 0.0, b_expr = 0.0, m_expr = 0.0, c_expr = 0.0, tspan = (0.0, 5.0),
        )
        @test res_d.termination_reason == "cash_payment_shortfall"
        @test res_d.boundaries.zero_cash_balance
        @test res_d.boundaries.cash_payment_shortfall
        @test isapprox(res_d.t_end, 1.2; atol = 1e-7)
        @test isapprox(Float64(res_d.sol[ent_d.portfolio.B][end]), 5000.0; atol = 1e-8)
    end

    @testset "5. Market price change: equity moves by holding exposure N * dP" begin
        spec = CashFundSpec(:ent, 0.12, 1.0, 0.0, 100.0, 8000.0, 500.0)
        ent, _, res = run_exogenous_entity(
            spec; P_expr = 100.0 - 3.0 * t, q_expr = 0.0, b_expr = 0.0, m_expr = 0.0, c_expr = 0.0, tspan = (0.0, 4.0),
        )
        @test res.termination_reason == "horizon"
        E_v = Float64.(res.sol[ent.accounting.E])
        @test isapprox(E_v[end] - E_v[1], 100.0 * (-3.0 * 4.0); atol = 1e-8)
    end

    @testset "6. Combined flows: integral equity identity and analytical parity" begin
        spec = CashFundSpec(:ent, 0.12, 1.0, 0.05, 100.0, 8000.0, 1500.0)
        ent, _, res = run_exogenous_entity(
            spec;
            P_expr = 100.0 - 2.0 * t,
            q_expr = 2.0,
            b_expr = 100.0,
            m_expr = 150.0,
            c_expr = 10.0,
            tspan = (0.0, 2.0),
            saveat = 0.05,
        )
        @test res.termination_reason == "horizon"
        ts = res.sol.t
        N_v = Float64.(res.sol[ent.portfolio.N])
        B_v = Float64.(res.sol[ent.portfolio.B])
        X_v = Float64.(res.sol[ent.portfolio.X])
        E_v = Float64.(res.sol[ent.accounting.E])

        # Exact closed-form checks for N(t), B(t), and E(t)
        # N(t) = 100 - 2t, B(t) = 8000 - 50t
        # dE/dt = (100 - 2t)(-2) - 0.05(8000 - 50t) - 10 = -610 + 6.5t
        # E(t) - E(0) = -610t + 3.25t^2
        @test isapprox(N_v[end], 96.0; atol = 1e-9)
        @test isapprox(B_v[end], 7900.0; atol = 1e-8)
        @test isapprox(E_v[end] - E_v[1], -610.0 * 2.0 + 3.25 * 4.0; atol = 1e-7)

        # Numerical integral check: ΔE == ∫ (N * dP/dt - r * B - c) dt
        rhs_v = N_v .* (-2.0) .- spec.r .* B_v .- 10.0
        trap_dE = sum(0.5 * (rhs_v[k] + rhs_v[k + 1]) * (ts[k + 1] - ts[k]) for k in 1:(length(ts) - 1))
        @test isapprox(E_v[end] - E_v[1], trap_dE; atol = 1e-6)
        @test all(isapprox.(E_v, (100.0 .- 2.0 .* ts) .* N_v .+ X_v .- B_v; atol = 1e-8))
    end

    @testset "7. Degenerate limit matches original shared_market (b=0, m=Pq, r=0, c=0, X0=0)" begin
        n = 10
        base_funds = default_fund_specs(n)
        cash_funds = [CashFundSpec(f.name, f.h, f.kappa, 0.0, f.N0, f.B0, 0.0) for f in base_funds]
        ms = MarketSpec(P_star = 100.0, P0 = 95.0, eta = 0.15, lam = 0.6 / n, p_floor = 1.0)

        m_orig = compose_financial_system(base_funds; market_spec = ms)
        s_orig = solve_financial_system(m_orig)

        m_cash_raw = build_cash_shared_market(cash_funds; market_spec = ms)
        m_cash = mtkcompile(m_cash_raw)
        @test length(unknowns(m_cash)) == 3 * n + 1  # N_i, B_i, X_i plus market P

        s_cash = solve(ODEProblem(m_cash, [], (0.0, 30.0)), Tsit5(); reltol = 1e-9, abstol = 1e-11, saveat = 0.1)

        P_orig = Float64.(s_orig.sol[m_orig.market.P])
        P_cash = Float64.(s_cash[m_cash_raw.market.P])
        @test maximum(abs.(P_cash .- P_orig)) < 1e-4

        for i in 1:n
            f_c = getproperty(m_cash_raw, cash_funds[i].name)
            f_o = m_orig.funds[i]
            @test maximum(abs.(Float64.(s_cash[f_c.portfolio.X]))) < 1e-12
            @test maximum(abs.(Float64.(s_cash[f_c.portfolio.N]) .- Float64.(s_orig.sol[f_o.portfolio.N]))) < 1e-4
            @test maximum(abs.(Float64.(s_cash[f_c.portfolio.B]) .- Float64.(s_orig.sol[f_o.portfolio.B]))) < 1e-2
        end
    end

    @testset "Boundary distinction: collateral, equity, holding exhaustion" begin
        # Equity exhaustion (E crosses 0 from positive while X stays positive)
        spec_e = CashFundSpec(:eq, 0.12, 1.0, 0.0, 100.0, 9500.0, 0.0)
        ent_e, _, res_e = run_exogenous_entity(
            spec_e; P_expr = 100.0 - 5.0 * t, q_expr = 0.0, b_expr = 0.0, m_expr = 0.0, c_expr = 0.0, tspan = (0.0, 3.0),
        )
        @test res_e.termination_reason == "equity_exhausted"
        @test res_e.boundaries.equity_exhausted
        @test res_e.boundaries.collateral_shortfall
        @test !res_e.boundaries.cash_payment_shortfall
        @test isapprox(res_e.t_end, 1.0; atol = 1e-7)
        @test isapprox(Float64(res_e.sol[ent_e.accounting.E][end]), 0.0; atol = 1e-6)

        # Holding exhaustion (N crosses 0 while selling)
        spec_n = CashFundSpec(:hd, 0.12, 1.0, 0.0, 10.0, 0.0, 500.0)
        ent_n, _, res_n = run_exogenous_entity(
            spec_n; P_expr = 100.0, q_expr = 4.0, b_expr = 0.0, m_expr = 0.0, c_expr = 0.0, tspan = (0.0, 5.0),
        )
        @test res_n.termination_reason == "holding_exhausted"
        @test res_n.boundaries.holding_exhausted
        @test !res_n.boundaries.collateral_shortfall
        @test isapprox(res_n.t_end, 2.5; atol = 1e-7)
        @test isapprox(Float64(res_n.sol[ent_n.portfolio.N][end]), 0.0; atol = 1e-7)
    end
end

@testset "VerityEngine V01-D: Funding and Liquidity Feedback" begin
    @testset "Single financing rate parameter (no duplicate portfolio.r_p)" begin
        spec = CashFundSpec(:ent, 0.12, 1.0, 0.04, 100.0, 8000.0, 1000.0)
        ent = build_cash_fund(name = :ent, spec = spec)
        raw = compose(
            System([ent.P ~ 100.0, ent.q ~ 0.0, ent.b ~ 0.0, ent.m ~ 0.0, ent.c ~ 0.0], t; name = :single_r),
            ent,
        )
        compiled = mtkcompile(raw)
        pnames = string.(parameters(compiled))
        r_params = filter(s -> endswith(s, "r_p"), pnames)
        @test length(r_params) == 1
        @test occursin("funding", r_params[1])
        @test !any(s -> occursin("portfolio", s) && endswith(s, "r_p"), pnames)
    end

    @testset "Zero cash balance vs cash payment shortfall & strict positive p_floor" begin
        # Zero cash with zero net outflow is VALID (not a shortfall!)
        s_ok = CashFundSpec(:z_ok, 0.12, 1.0, 0.0, 100.0, 8000.0, 0.0)
        e_ok = build_cash_fund(name = :z_ok, spec = s_ok)
        c_ok = mtkcompile(compose(System([e_ok.P ~ 100.0, e_ok.q ~ 0.0, e_ok.b ~ 0.0, e_ok.m ~ 0.0, e_ok.c ~ 0.0], t; name = :zok_s), e_ok))
        r_ok = solve_cash_entity(c_ok, e_ok; tspan = (0.0, 2.0))
        @test r_ok.termination_reason == "horizon"
        @test r_ok.boundaries.zero_cash_balance
        @test !r_ok.boundaries.cash_payment_shortfall

        # Zero cash with positive interest obligation immediately triggers cash_payment_shortfall
        s_bad = CashFundSpec(:z_bad, 0.12, 1.0, 0.05, 100.0, 8000.0, 0.0)
        e_bad = build_cash_fund(name = :z_bad, spec = s_bad)
        c_bad = mtkcompile(compose(System([e_bad.P ~ 100.0, e_bad.q ~ 0.0, e_bad.b ~ 0.0, e_bad.m ~ 0.0, e_bad.c ~ 0.0], t; name = :zbad_s), e_bad))
        r_bad = solve_cash_entity(c_bad, e_bad; tspan = (0.0, 2.0))
        @test r_bad.termination_reason == "cash_payment_shortfall"
        @test r_bad.boundaries.zero_cash_balance
        @test r_bad.boundaries.cash_payment_shortfall
        @test isapprox(r_bad.t_end, 0.0; atol = 1e-12)

        # Strictly positive p_floor enforced on price-dividing models
        bf = [BufferedCashFundSpec(:f1, 0.12, 0.02, 100.0, 8000.0, 500.0, 0.0, 1.0, 1.0)]
        @test_throws ArgumentError build_buffered_cash_shared_market(bf; market_spec = MarketSpec(p_floor = 0.0))
        @test_throws ArgumentError build_buffered_cash_shared_market(bf; market_spec = MarketSpec(p_floor = -1.0))
        @test_throws ArgumentError build_buffered_cash_fund(name = :f1, spec = bf[1], p_min = 0.0)
        @test_throws ArgumentError build_buffered_cash_fund(
            name = :f1,
            spec = BufferedCashFundSpec(:f1, 0.12, 0.02, 100.0, 8000.0, -10.0, 0.0, 1.0, 1.0),
        )
    end

    @testset "Cash-buffer pecking order, reserve floor, and equity identity" begin
        # Single entity: C=9500, F=8360, B=9000 => G=640; X=1200, Xmin=800 => Xa=400
        # mc = min(1*640, 1*400) = 400, q = (640-400)/95 = 240/95, m = 400 + 240 = 640
        spec = BufferedCashFundSpec(:buf, 0.12, 0.03, 100.0, 9000.0, 1200.0, 800.0, 1.0, 1.0)
        ent = build_buffered_cash_fund(name = :buf, spec = spec, p_min = 1.0)
        compiled = mtkcompile(compose(System([ent.P ~ 95.0], t; name = :buf_demo), ent))
        res = solve_cash_entity(compiled, ent; tspan = (0.0, 2.0), saveat = 0.01)

        @test isapprox(Float64(res.sol[ent.liquidity.Xa][1]), 400.0; atol = 1e-9)
        @test isapprox(Float64(res.sol[ent.liquidity.mc][1]), 400.0; atol = 1e-9)
        @test isapprox(Float64(res.sol[ent.liquidity.q][1]), 240.0 / 95.0; atol = 1e-9)
        @test isapprox(Float64(res.sol[ent.liquidity.m][1]), 640.0; atol = 1e-9)
        @test res.termination_reason == "horizon"

        # Equity identity: ΔE == ∫(-r*B) dt (fixed P = 95 => dP = 0)
        ts = res.sol.t
        B_v = Float64.(res.sol[ent.portfolio.B])
        E_v = Float64.(res.sol[ent.accounting.E])
        rhs = -spec.r .* B_v
        trap_dE = sum(0.5 * (rhs[k] + rhs[k + 1]) * (ts[k + 1] - ts[k]) for k in 1:(length(ts) - 1))
        @test isapprox(E_v[end] - E_v[1], trap_dE; atol = 1e-3)
    end

    @testset "Buffered shared market: degenerate parity, P_floor, and cash shortfall" begin
        # 1) Degenerate parity (X0=0, Xmin=0, r=0) matches original shared_market
        n = 10
        base = default_fund_specs(n)
        buf_deg = [BufferedCashFundSpec(f.name, f.h, 0.0, f.N0, f.B0, 0.0, 0.0, f.kappa, 1.0) for f in base]
        ms = MarketSpec(P_star = 100.0, P0 = 95.0, eta = 0.15, lam = 0.6 / n, p_floor = 1.0)
        orig_model = compose_financial_system(base; market_spec = ms)
        orig_sim = solve_financial_system(orig_model)

        raw_deg = build_buffered_cash_shared_market(buf_deg; market_spec = ms)
        @test length(equations(raw_deg)) > 0  # uncompiled inspection still works
        model_deg = compose_buffered_cash_shared_market(buf_deg; market_spec = ms)
        deg_res = solve_buffered_cash_shared_market(model_deg; stop_on = (:P_floor,))
        @test deg_res.termination_reason == "horizon"
        @test maximum(abs.(Float64.(deg_res.sol[model_deg.market.P]) .- Float64.(orig_sim.sol[orig_model.market.P]))) < 1e-4
        for i in 1:n
            st = deg_res.boundaries[buf_deg[i].name]
            @test st.zero_cash_balance
            @test !st.cash_payment_shortfall
            fc = model_deg.fund_systems[i]
            @test maximum(abs.(Float64.(deg_res.sol[fc.portfolio.X]))) < 1e-12
        end

        # 2) Shared-market P_floor termination
        bf1 = [BufferedCashFundSpec(:f1, 0.10, 0.0, 100.0, 9000.0, 0.0, 0.0, 0.8, 1.0)]
        shock_ms = MarketSpec(P_star = 100.0, P0 = 95.0, eta = 0.01, lam = 5.0, p_floor = 20.0)
        model_p = compose_buffered_cash_shared_market(bf1; market_spec = shock_ms)
        res_p = solve_buffered_cash_shared_market(model_p; stop_on = (:P_floor,))
        @test res_p.termination_reason == "P_floor"
        @test res_p.triggered_fund === nothing
        @test isapprox(Float64(res_p.sol[model_p.market.P][end]), 20.0; atol = 1e-4)

        # 3) Shared-market cash_payment_shortfall reports triggering fund
        bf_drain = [
            BufferedCashFundSpec(:f1, 0.10, 0.10, 100.0, 9000.0, 500.0, 400.0, 0.8, 1.0),
            BufferedCashFundSpec(:f2, 0.10, 0.01, 100.0, 9000.0, 5000.0, 0.0, 0.8, 1.0),
        ]
        model_d = compose_buffered_cash_shared_market(bf_drain; market_spec = MarketSpec(lam = 0.3, p_floor = 1.0))
        res_d = solve_buffered_cash_shared_market(model_d; tspan = (0.0, 5.0))
        @test res_d.termination_reason == "cash_payment_shortfall"
        @test res_d.triggered_fund == :f1
        @test res_d.boundaries[:f1].cash_payment_shortfall
        @test !res_d.boundaries[:f2].cash_payment_shortfall

        # 4) Shared-market initial X0 = 0 with positive interest immediately reports cash_payment_shortfall
        bf_zero_bad = [BufferedCashFundSpec(:f1, 0.10, 0.02, 100.0, 9000.0, 0.0, 0.0, 0.8, 1.0)]
        zb_ms = MarketSpec(lam = 0.6, p_floor = 1.0)
        model_zb = compose_buffered_cash_shared_market(bf_zero_bad; market_spec = zb_ms)
        res_zb = solve_buffered_cash_shared_market(model_zb; tspan = (0.0, 5.0))
        @test res_zb.termination_reason == "cash_payment_shortfall"
        @test res_zb.triggered_fund == :f1
        @test isapprox(res_zb.t_end, 0.0; atol = 1e-12)
        @test res_zb.boundaries[:f1].cash_payment_shortfall
    end

    @testset "Unified parameter domain, finiteness, and strict p_floor (V01-E hardening)" begin
        # Funding domain and finiteness checks
        @test_throws ArgumentError build_funding(name = :bad_h1, h = -0.1, r = 0.02)
        @test_throws ArgumentError build_funding(name = :bad_h2, h = 1.1, r = 0.02)
        @test_throws ArgumentError build_funding(name = :bad_r, h = 0.1, r = -0.01)
        @test_throws ArgumentError build_funding(name = :bad_inf, h = 0.1, r = Inf)
        @test_throws ArgumentError build_funding_surcharged(name = :bad_beta, h = 0.1, r = 0.02, beta = -0.1)
        @test_throws ArgumentError build_funding_surcharged(name = :bad_ell, h = 0.1, r = 0.02, ell0 = NaN)

        # Original shared_market now also enforces strictly positive p_floor
        funds1 = default_fund_specs(1)
        m_zero = compose_financial_system(funds1; market_spec = MarketSpec(p_floor = 0.0))
        @test_throws ArgumentError solve_financial_system(m_zero)

        # Separate stock_tol and flow_tol validation
        bf = [BufferedCashFundSpec(:f1, 0.10, 0.0, 100.0, 9000.0, 1000.0, 0.0, 0.8, 1.0)]
        model = compose_buffered_cash_shared_market(bf; market_spec = MarketSpec(lam = 0.6, p_floor = 1.0))
        @test_throws ArgumentError solve_buffered_cash_shared_market(model; stock_tol = -1.0)
        @test_throws ArgumentError solve_buffered_cash_shared_market(model; flow_tol = NaN)
    end
end
