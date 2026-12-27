#!/usr/bin/env julia
# V01-D Financial Experiments: Cash Buffer, Reserve Floor, Financing Rate,
# Market Impact, and Agent Heterogeneity / Contagion Spillover.
#
# Writes:
#   results/summary.csv
#   results/fig_liquidity_feedback.svg

using ModelingToolkit
using OrdinaryDiffEq
using Printf
using VerityEngine

const RESULTS_DIR = joinpath(@__DIR__, "results")
mkpath(RESULTS_DIR)

function trapz(ts::AbstractVector{Float64}, ys::AbstractVector{Float64})
    length(ts) < 2 && return 0.0
    return sum(0.5 * (ys[k] + ys[k + 1]) * (ts[k + 1] - ts[k]) for k in 1:(length(ts) - 1))
end

function run_single_buffered(spec::BufferedCashFundSpec; ms::MarketSpec, tspan = (0.0, 20.0), saveat = 0.1)
    model = compose_buffered_cash_shared_market([spec]; market_spec = ms)
    res = solve_buffered_cash_shared_market(model; tspan = tspan, saveat = saveat)
    f = model.fund_systems[1]
    ts = Float64.(res.sol.t)
    P_v = Float64.(res.sol[model.market.P])
    G_v = Float64.(res.sol[f.funding.G])
    q_v = Float64.(res.sol[f.liquidity.q])
    N_v = Float64.(res.sol[f.portfolio.N])
    B_v = Float64.(res.sol[f.portfolio.B])
    X_v = Float64.(res.sol[f.portfolio.X])
    E_v = Float64.(res.sol[f.accounting.E])
    i_v = Float64.(res.sol[f.funding.cost])

    cum_q = zeros(length(ts))
    for k in 2:length(ts)
        cum_q[k] = cum_q[k - 1] + 0.5 * (q_v[k - 1] + q_v[k]) * (ts[k] - ts[k - 1])
    end

    # Equity identity residual across trajectory: ΔE ≈ ∫(N dP - interest dt)
    dE_rhs = sum(
        0.5 * (N_v[k] + N_v[k + 1]) * (P_v[k + 1] - P_v[k]) -
        0.5 * (i_v[k] + i_v[k + 1]) * (ts[k + 1] - ts[k])
        for k in 1:(length(ts) - 1)
    )
    eq_res = abs((E_v[end] - E_v[1]) - dE_rhs)
    cash_exhaust_t = res.termination_reason == "cash_payment_shortfall" ? @sprintf("%.3f", res.t_end) : "none"

    return (
        ts = ts, P = P_v, G = G_v, q = q_v, cum_q = cum_q, N = N_v, B = B_v, X = X_v, E = E_v,
        termination = res.termination_reason,
        t_end = res.t_end,
        peak_G = maximum(G_v),
        final_G = G_v[end],
        cum_sales = cum_q[end],
        min_P = minimum(P_v),
        cash_exhaust_t = cash_exhaust_t,
        dE = E_v[end] - E_v[1],
        eq_res = eq_res,
    )
end

function run_multi_buffered(funds::Vector{BufferedCashFundSpec}, ms::MarketSpec; tspan = (0.0, 20.0), saveat = 0.1)
    model = compose_buffered_cash_shared_market(funds; market_spec = ms)
    res = solve_buffered_cash_shared_market(model; tspan = tspan, saveat = saveat)
    ts = Float64.(res.sol.t)
    P_v = Float64.(res.sol[model.market.P])

    tot_G = zeros(length(ts))
    tot_q = zeros(length(ts))
    tot_dE = 0.0
    max_eq_res = 0.0
    fund_data = Dict{Symbol,NamedTuple}()

    for (spec, f) in zip(funds, model.fund_systems)
        G_v = Float64.(res.sol[f.funding.G])
        q_v = Float64.(res.sol[f.liquidity.q])
        N_v = Float64.(res.sol[f.portfolio.N])
        X_v = Float64.(res.sol[f.portfolio.X])
        E_v = Float64.(res.sol[f.accounting.E])
        i_v = Float64.(res.sol[f.funding.cost])
        tot_G .+= G_v
        tot_q .+= q_v
        dE_i = E_v[end] - E_v[1]
        tot_dE += dE_i
        dE_rhs = sum(
            0.5 * (N_v[k] + N_v[k + 1]) * (P_v[k + 1] - P_v[k]) -
            0.5 * (i_v[k] + i_v[k + 1]) * (ts[k + 1] - ts[k])
            for k in 1:(length(ts) - 1)
        )
        max_eq_res = max(max_eq_res, abs(dE_i - dE_rhs))
        fund_data[spec.name] = (G = G_v, q = q_v, N = N_v, X = X_v, E = E_v, cum_q = trapz(ts, q_v), dE = dE_i)
    end

    cash_exhaust_t = res.termination_reason == "cash_payment_shortfall" ? @sprintf("%.3f", res.t_end) : "none"
    return (
        ts = ts, P = P_v, tot_G = tot_G, tot_q = tot_q,
        termination = res.termination_reason,
        triggered_fund = res.triggered_fund,
        t_end = res.t_end,
        peak_G = maximum(tot_G),
        final_G = tot_G[end],
        cum_sales = trapz(ts, tot_q),
        min_P = minimum(P_v),
        cash_exhaust_t = cash_exhaust_t,
        dE = tot_dE,
        eq_res = max_eq_res,
        funds = fund_data,
    )
end

# --- Minimal zero-dependency SVG plotting helpers ---
function _svg_polyline(xs, ys, x0, y0, w, h, xmin, xmax, ymin, ymax, color; dash = "")
    pts = IOBuffer()
    for (x, y) in zip(xs, ys)
        px = x0 + (x - xmin) / max(xmax - xmin, 1e-12) * w
        py = y0 + h - (y - ymin) / max(ymax - ymin, 1e-12) * h
        @printf(pts, "%.1f,%.1f ", px, py)
    end
    d_attr = isempty(dash) ? "" : " stroke-dasharray=\"$dash\""
    return "<polyline fill=\"none\" stroke=\"$color\" stroke-width=\"2\"$d_attr points=\"$(String(take!(pts)))\"/>"
end

function _svg_panel(io, title, xlabel, ylabel, x0, y0, w, h, series_list; xmin = nothing, xmax = nothing, ymin = nothing, ymax = nothing)
    all_x = vcat([s.x for s in series_list]...)
    all_y = vcat([s.y for s in series_list]...)
    xlo = xmin === nothing ? minimum(all_x) : xmin
    xhi = xmax === nothing ? maximum(all_x) : xmax
    ylo = ymin === nothing ? minimum(all_y) : ymin
    yhi = ymax === nothing ? maximum(all_y) : ymax
    ypad = 0.08 * max(yhi - ylo, 1.0)
    ylo -= ypad
    yhi += ypad

    println(io, "<rect x=\"$x0\" y=\"$y0\" width=\"$w\" height=\"$h\" fill=\"#ffffff\" stroke=\"#d0d7de\" stroke-width=\"1\"/>")
    # Horizontal grid lines (4 ticks)
    for k in 0:4
        yv = ylo + k * (yhi - ylo) / 4
        py = y0 + h - (yv - ylo) / (yhi - ylo) * h
        @printf(io, "<line x1=\"%.1f\" y1=\"%.1f\" x2=\"%.1f\" y2=\"%.1f\" stroke=\"#eef1f4\" stroke-width=\"1\"/>\n", x0, py, x0 + w, py)
        @printf(io, "<text x=\"%.1f\" y=\"%.1f\" font-size=\"10\" fill=\"#57606a\" text-anchor=\"end\">%.1f</text>\n", x0 - 6, py + 3, yv)
    end
    # Vertical grid lines (4 ticks)
    for k in 0:4
        xv = xlo + k * (xhi - xlo) / 4
        px = x0 + (xv - xlo) / (xhi - xlo) * w
        @printf(io, "<line x1=\"%.1f\" y1=\"%.1f\" x2=\"%.1f\" y2=\"%.1f\" stroke=\"#eef1f4\" stroke-width=\"1\"/>\n", px, y0, px, y0 + h)
        @printf(io, "<text x=\"%.1f\" y=\"%.1f\" font-size=\"10\" fill=\"#57606a\" text-anchor=\"middle\">%.0f</text>\n", px, y0 + h + 14, xv)
    end
    for s in series_list
        println(io, _svg_polyline(s.x, s.y, x0, y0, w, h, xlo, xhi, ylo, yhi, s.color; dash = get(s, :dash, "")))
    end
    # Title & axis labels
    @printf(io, "<text x=\"%.1f\" y=\"%.1f\" font-size=\"13\" font-weight=\"600\" fill=\"#1f2328\">%s</text>\n", x0, y0 - 10, title)
    @printf(io, "<text x=\"%.1f\" y=\"%.1f\" font-size=\"10\" fill=\"#57606a\" text-anchor=\"middle\">%s</text>\n", x0 + w / 2, y0 + h + 28, xlabel)
    @printf(io, "<text x=\"%.1f\" y=\"%.1f\" font-size=\"10\" fill=\"#57606a\" text-anchor=\"middle\" transform=\"rotate(-90 %.1f %.1f)\">%s</text>\n", x0 - 44, y0 + h / 2, x0 - 44, y0 + h / 2, ylabel)
    # Compact legend top-right
    for (idx, s) in enumerate(series_list)
        lx = x0 + w - 135
        ly = y0 + 16 + (idx - 1) * 15
        d_attr = isempty(get(s, :dash, "")) ? "" : " stroke-dasharray=\"$(s.dash)\""
        @printf(io, "<line x1=\"%.1f\" y1=\"%.1f\" x2=\"%.1f\" y2=\"%.1f\" stroke=\"%s\" stroke-width=\"2\"%s/>\n", lx, ly - 3, lx + 16, ly - 3, s.color, d_attr)
        @printf(io, "<text x=\"%.1f\" y=\"%.1f\" font-size=\"10\" fill=\"#24292f\">%s</text>\n", lx + 21, ly, s.label)
    end
end

function main()
    rows = String[]
    push!(rows, "experiment,case,termination,t_end,peak_G,final_G,cum_sales,min_P,cash_exhaust_t,dE,eq_res,spillover_max_dP,spillover_max_dN2")

    ms_single = MarketSpec(P_star = 100.0, P0 = 95.0, eta = 0.15, lam = 0.6, p_floor = 1.0)
    palette = ["#cf222e", "#0969da", "#1a7f37"]

    # --- Experiment 1: Cash Buffer (X0 = 0, 500, 1500, pure buffer r = 0.0 so all run full horizon) ---
    exp1_series = NamedTuple[]
    for (i, X0) in enumerate((0.0, 500.0, 1500.0))
        spec = BufferedCashFundSpec(:f1, 0.10, 0.0, 100.0, 9000.0, X0, 0.0, 0.8, 1.0)
        r = run_single_buffered(spec; ms = ms_single)
        push!(exp1_series, (x = r.ts, y = r.P, color = palette[i], label = "X0 = $(Int(X0))", dash = i == 1 ? "4,3" : ""))
        push!(rows, @sprintf("cash_buffer,X0_%d_r0,%s,%.3f,%.2f,%.2f,%.2f,%.2f,%s,%.2f,%.2e,NA,NA",
            Int(X0), r.termination, r.t_end, r.peak_G, r.final_G, r.cum_sales, r.min_P, r.cash_exhaust_t, r.dE, r.eq_res))
    end

    # --- Experiment 2: Minimum Cash Reserve (Xmin = 0, 500, 1000 at X0 = 1200) ---
    exp2_series = NamedTuple[]
    for (i, Xmin) in enumerate((0.0, 500.0, 1000.0))
        spec = BufferedCashFundSpec(:f1, 0.10, 0.02, 100.0, 9000.0, 1200.0, Xmin, 0.8, 1.0)
        r = run_single_buffered(spec; ms = ms_single)
        push!(exp2_series, (x = r.ts, y = r.cum_q, color = palette[i], label = "Xmin = $(Int(Xmin))", dash = i == 3 ? "4,3" : ""))
        push!(rows, @sprintf("reserve_floor,Xmin_%d,%s,%.3f,%.2f,%.2f,%.2f,%.2f,%s,%.2f,%.2e,NA,NA",
            Int(Xmin), r.termination, r.t_end, r.peak_G, r.final_G, r.cum_sales, r.min_P, r.cash_exhaust_t, r.dE, r.eq_res))
    end

    # --- Experiment 3: Financing Rate (r = 0.0, 0.03, 0.08 at X0 = 1000, Xmin = 0) ---
    exp3_series = NamedTuple[]
    for (i, rate) in enumerate((0.0, 0.03, 0.08))
        spec = BufferedCashFundSpec(:f1, 0.10, rate, 100.0, 9000.0, 1000.0, 0.0, 0.8, 1.0)
        r = run_single_buffered(spec; ms = ms_single)
        push!(exp3_series, (x = r.ts, y = r.X, color = palette[i], label = "r = $(rate)", dash = i == 3 ? "4,3" : ""))
        push!(rows, @sprintf("financing_rate,r_%.2f,%s,%.3f,%.2f,%.2f,%.2f,%.2f,%s,%.2f,%.2e,NA,NA",
            rate, r.termination, r.t_end, r.peak_G, r.final_G, r.cum_sales, r.min_P, r.cash_exhaust_t, r.dE, r.eq_res))
    end

    # --- Experiment 4: Market Impact (lam = 0.03, 0.06, 0.15 on n=10 shared market) ---
    n = 10
    base_specs = default_fund_specs(n)
    for lam in (0.03, 0.06, 0.15)
        funds = [
            BufferedCashFundSpec(f.name, f.h, 0.01, f.N0, f.B0, 800.0, 200.0, f.kappa, 1.0)
            for f in base_specs
        ]
        ms = MarketSpec(P_star = 100.0, P0 = 95.0, eta = 0.15, lam = lam, p_floor = 1.0)
        r = run_multi_buffered(funds, ms)
        push!(rows, @sprintf("market_impact,lam_%.2f,%s,%.3f,%.2f,%.2f,%.2f,%.2f,%s,%.2f,%.2e,NA,NA",
            lam, r.termination, r.t_end, r.peak_G, r.final_G, r.cum_sales, r.min_P, r.cash_exhaust_t, r.dE, r.eq_res))
    end

    # --- Experiment 5: Agent Heterogeneity & Spillover (only fund_1 loses cash buffer) ---
    ms10 = MarketSpec(P_star = 100.0, P0 = 95.0, eta = 0.15, lam = 0.6 / n, p_floor = 1.0)
    het_base = [
        BufferedCashFundSpec(f.name, f.h, 0.01, f.N0, f.B0, 1200.0, 0.0, f.kappa, 1.0)
        for f in base_specs
    ]
    het_shock = [
        BufferedCashFundSpec(f.name, f.h, 0.01, f.N0, f.B0, i == 1 ? 0.0 : 1200.0, 0.0, f.kappa, 1.0)
        for (i, f) in enumerate(base_specs)
    ]
    # Note: fund_1 in het_shock has r=0.01 and X0=0 => immediate payment shortfall if stopped on cash shortfall,
    # so use stop_on=(:P_floor,) for the pure liquidity comparison vs r=0.0, and also record r=0.01 stop case.
    het_base_r0 = [
        BufferedCashFundSpec(f.name, f.h, 0.0, f.N0, f.B0, 1200.0, 0.0, f.kappa, 1.0)
        for f in base_specs
    ]
    het_shock_r0 = [
        BufferedCashFundSpec(f.name, f.h, 0.0, f.N0, f.B0, i == 1 ? 0.0 : 1200.0, 0.0, f.kappa, 1.0)
        for (i, f) in enumerate(base_specs)
    ]
    rb = run_multi_buffered(het_base_r0, ms10)
    rs = run_multi_buffered(het_shock_r0, ms10)
    max_dP = maximum(abs.(rs.P .- rb.P))
    max_dN2 = maximum(abs.(rs.funds[:fund_2].N .- rb.funds[:fund_2].N))
    exp4_series = [
        (x = rb.ts, y = rb.P, color = "#0969da", label = "All X0=1200", dash = ""),
        (x = rs.ts, y = rs.P, color = "#cf222e", label = "fund_1 X0=0", dash = "4,3"),
    ]
    push!(rows, @sprintf("heterogeneity,all_buffered_r0,%s,%.3f,%.2f,%.2f,%.2f,%.2f,%s,%.2f,%.2e,0.00,0.00",
        rb.termination, rb.t_end, rb.peak_G, rb.final_G, rb.cum_sales, rb.min_P, rb.cash_exhaust_t, rb.dE, rb.eq_res))
    push!(rows, @sprintf("heterogeneity,fund1_no_buffer_r0,%s,%.3f,%.2f,%.2f,%.2f,%.2f,%s,%.2f,%.2e,%.4f,%.4f",
        rs.termination, rs.t_end, rs.peak_G, rs.final_G, rs.cum_sales, rs.min_P, rs.cash_exhaust_t, rs.dE, rs.eq_res, max_dP, max_dN2))

    # Write CSV summary
    csv_path = joinpath(RESULTS_DIR, "summary.csv")
    write(csv_path, join(rows, "\n") * "\n")

    # Write 2x2 publication-style SVG chart
    svg_path = joinpath(RESULTS_DIR, "fig_liquidity_feedback.svg")
    open(svg_path, "w") do io
        println(io, "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"1040\" height=\"660\" viewBox=\"0 0 1040 660\" font-family=\"ui-sans-serif, system-ui, -apple-system, sans-serif\">")
        println(io, "<rect width=\"1040\" height=\"660\" fill=\"#f6f8fa\"/>")
        println(io, "<text x=\"520\" y=\"30\" font-size=\"17\" font-weight=\"700\" fill=\"#1f2328\" text-anchor=\"middle\">VerityEngine V01-D: Funding &amp; Liquidity Feedback Experiments</text>")
        _svg_panel(io, "A. Cash Buffer Effect on Market Price P(t)", "Model Time t", "Price P(t)", 75, 72, 410, 230, exp1_series; xmin = 0.0, xmax = 20.0)
        _svg_panel(io, "B. Reserve Floor Xmin Effect on Cumulative Sales", "Model Time t", "Cum. Sales ∫q dt", 575, 72, 410, 230, exp2_series; xmin = 0.0, xmax = 20.0)
        _svg_panel(io, "C. Financing Rate r Effect on Cash Balance X(t)", "Model Time t", "Cash X(t)", 75, 376, 410, 230, exp3_series; xmin = 0.0, xmax = 20.0)
        _svg_panel(io, "D. Heterogeneous Buffer Loss (fund_1 X0: 1200 → 0)", "Model Time t", "Market Price P(t)", 575, 376, 410, 230, exp4_series; xmin = 0.0, xmax = 20.0)
        println(io, "</svg>")
    end

    println("Wrote: $csv_path")
    println("Wrote: $svg_path")
    println("\n" * join(rows, "\n"))
end

main()
