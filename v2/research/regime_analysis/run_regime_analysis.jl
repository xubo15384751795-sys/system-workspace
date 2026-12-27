#!/usr/bin/env julia
# V01-E — Financial Dynamics and Regime Analysis
#
# E01: Regime classification & local analytical vs finite-difference Jacobian
# E02: Feedback stability index R = (1 - h) * N * lam / (h * P) & cash-vs-sale gap identity
# E03: Critical boundary arrival times over (X0, r, h, lam)
# E04: Multi-agent systemic spillover decomposition into regime switching
#
# Writes CSV tables and results/fig_regime_analysis.svg.

using LinearAlgebra
using Printf
using VerityEngine

const RESULTS_DIR = joinpath(@__DIR__, "results")
mkpath(RESULTS_DIR)

# --- E01 helpers: exact single-agent RHS and analytical Jacobian per regime ---
function single_rhs(z, p)
    P, N, B, X = z
    G = max(B - (1.0 - p.h) * P * N, 0.0)
    d = p.kappa_c * G
    a = p.kappa_x * max(X - p.Xmin, 0.0)
    mc = min(d, a)
    q = (N > 0.0 && P >= p.p_floor) ? max(d - mc, 0.0) / P : 0.0
    dP = p.eta * (p.P_star - P) - p.lam * q
    dN = -q
    dB = -mc - P * q
    dX = -mc - p.r * B
    return [dP, dN, dB, dX]
end

function classify_regime(P, N, B, X, p)
    G = max(B - (1.0 - p.h) * P * N, 0.0)
    G <= 1e-9 && return :normal
    d = p.kappa_c * G
    a = p.kappa_x * max(X - p.Xmin, 0.0)
    a <= 1e-9 && return :fire_sale
    d <= a && return :cash_only
    return :mixed
end

function analytical_jacobian(z, p)
    P, N, B, X = z
    reg = classify_regime(P, N, B, X, p)
    h, kc, kx, eta, lam, r = p.h, p.kappa_c, p.kappa_x, p.eta, p.lam, p.r
    # Gradients of G = B - (1-h)*P*N when G > 0
    gP = -(1.0 - h) * N
    gN = -(1.0 - h) * P
    gB = 1.0
    J = zeros(4, 4)
    J[1, 1] = -eta
    J[4, 3] = -r

    if reg == :normal
        return reg, J
    elseif reg == :cash_only
        # mc = kc * G, q = 0
        J[3, 1] -= kc * gP
        J[3, 2] -= kc * gN
        J[3, 3] -= kc * gB
        J[4, 1] -= kc * gP
        J[4, 2] -= kc * gN
        J[4, 3] -= kc * gB
        return reg, J
    elseif reg == :mixed
        # mc = kx*(X - Xmin), q = (kc*G - mc)/P
        mcX = kx
        qP = (kc * gP * P - (kc * (B - (1.0 - h) * P * N) - kx * (X - p.Xmin))) / (P * P)
        qN = kc * gN / P
        qB = kc * gB / P
        qX = -kx / P
        J[1, 1] -= lam * qP; J[1, 2] -= lam * qN; J[1, 3] -= lam * qB; J[1, 4] -= lam * qX
        J[2, 1] -= qP;       J[2, 2] -= qN;       J[2, 3] -= qB;       J[2, 4] -= qX
        # dB = -kc * G
        J[3, 1] -= kc * gP;  J[3, 2] -= kc * gN;  J[3, 3] -= kc * gB
        # dX = -kx*(X - Xmin) - r*B
        J[4, 4] -= mcX
        return reg, J
    else # :fire_sale (mc = 0, q = kc*G/P)
        G = B - (1.0 - h) * P * N
        qP = (kc * gP * P - kc * G) / (P * P)
        qN = kc * gN / P
        qB = kc * gB / P
        J[1, 1] -= lam * qP; J[1, 2] -= lam * qN; J[1, 3] -= lam * qB
        J[2, 1] -= qP;       J[2, 2] -= qN;       J[2, 3] -= qB
        J[3, 1] -= kc * gP;  J[3, 2] -= kc * gN;  J[3, 3] -= kc * gB
        return reg, J
    end
end

function fd_jacobian(z, p; eps = 1e-6)
    J = zeros(4, 4)
    for j in 1:4
        dz = zeros(4); dz[j] = eps
        J[:, j] = (single_rhs(z + dz, p) - single_rhs(z - dz, p)) / (2.0 * eps)
    end
    return J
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

function _svg_panel(io, title, xlabel, ylabel, x0, y0, w, h, series_list; xmin = nothing, xmax = nothing, ymin = nothing, ymax = nothing, hline = nothing)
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
    for k in 0:4
        yv = ylo + k * (yhi - ylo) / 4
        py = y0 + h - (yv - ylo) / (yhi - ylo) * h
        @printf(io, "<line x1=\"%.1f\" y1=\"%.1f\" x2=\"%.1f\" y2=\"%.1f\" stroke=\"#eef1f4\" stroke-width=\"1\"/>\n", x0, py, x0 + w, py)
        @printf(io, "<text x=\"%.1f\" y=\"%.1f\" font-size=\"10\" fill=\"#57606a\" text-anchor=\"end\">%.1f</text>\n", x0 - 6, py + 3, yv)
    end
    for k in 0:4
        xv = xlo + k * (xhi - xlo) / 4
        px = x0 + (xv - xlo) / (xhi - xlo) * w
        @printf(io, "<line x1=\"%.1f\" y1=\"%.1f\" x2=\"%.1f\" y2=\"%.1f\" stroke=\"#eef1f4\" stroke-width=\"1\"/>\n", px, y0, px, y0 + h)
        @printf(io, "<text x=\"%.1f\" y=\"%.1f\" font-size=\"10\" fill=\"#57606a\" text-anchor=\"middle\">%.1f</text>\n", px, y0 + h + 14, xv)
    end
    if hline !== nothing && ylo <= hline <= yhi
        py = y0 + h - (hline - ylo) / (yhi - ylo) * h
        @printf(io, "<line x1=\"%.1f\" y1=\"%.1f\" x2=\"%.1f\" y2=\"%.1f\" stroke=\"#8c959f\" stroke-width=\"1.2\" stroke-dasharray=\"3,3\"/>\n", x0, py, x0 + w, py)
    end
    for s in series_list
        println(io, _svg_polyline(s.x, s.y, x0, y0, w, h, xlo, xhi, ylo, yhi, s.color; dash = get(s, :dash, "")))
    end
    @printf(io, "<text x=\"%.1f\" y=\"%.1f\" font-size=\"13\" font-weight=\"600\" fill=\"#1f2328\">%s</text>\n", x0, y0 - 10, title)
    @printf(io, "<text x=\"%.1f\" y=\"%.1f\" font-size=\"10\" fill=\"#57606a\" text-anchor=\"middle\">%s</text>\n", x0 + w / 2, y0 + h + 28, xlabel)
    @printf(io, "<text x=\"%.1f\" y=\"%.1f\" font-size=\"10\" fill=\"#57606a\" text-anchor=\"middle\" transform=\"rotate(-90 %.1f %.1f)\">%s</text>\n", x0 - 46, y0 + h / 2, x0 - 46, y0 + h / 2, ylabel)
    for (idx, s) in enumerate(series_list)
        lx = x0 + w - 150
        ly = y0 + 16 + (idx - 1) * 15
        d_attr = isempty(get(s, :dash, "")) ? "" : " stroke-dasharray=\"$(s.dash)\""
        @printf(io, "<line x1=\"%.1f\" y1=\"%.1f\" x2=\"%.1f\" y2=\"%.1f\" stroke=\"%s\" stroke-width=\"2\"%s/>\n", lx, ly - 3, lx + 16, ly - 3, s.color, d_attr)
        @printf(io, "<text x=\"%.1f\" y=\"%.1f\" font-size=\"10\" fill=\"#24292f\">%s</text>\n", lx + 21, ly, s.label)
    end
end

function main()
    # === E01: Regime dynamics & local Jacobian verification ===
    p_base = (h = 0.10, kappa_c = 0.8, kappa_x = 1.0, Xmin = 100.0, eta = 0.15, lam = 0.6, P_star = 100.0, r = 0.02, p_floor = 1.0)
    regime_states = [
        (:normal,    [100.0, 100.0, 8000.0, 500.0]),
        (:cash_only, [95.0,  100.0, 9000.0, 800.0]),
        (:mixed,     [95.0,  100.0, 9000.0, 300.0]),
        (:fire_sale, [95.0,  100.0, 9000.0, 50.0]),  # strictly inside X < Xmin = 100 (away from kink)
    ]
    e01_rows = ["regime,P,N,B,X,max_jac_diff,eig_max_real"]
    for (expected_reg, z) in regime_states
        reg, Ja = analytical_jacobian(z, p_base)
        @assert reg == expected_reg "Expected $expected_reg, got $reg"
        Jf = fd_jacobian(z, p_base)
        max_diff = maximum(abs.(Ja .- Jf))
        eig_max = maximum(real.(eigvals(Ja)))
        push!(e01_rows, @sprintf("%s,%.1f,%.1f,%.1f,%.1f,%.3e,%.5f", reg, z[1], z[2], z[3], z[4], max_diff, eig_max))
    end
    write(joinpath(RESULTS_DIR, "e01_jacobian.csv"), join(e01_rows, "\n") * "\n")

    # Panel A: single-entity trajectory switching across mixed -> fire_sale (Xmin=100, X0=450, r=0.02)
    spec_sw = BufferedCashFundSpec(:f1, 0.10, 0.02, 100.0, 9000.0, 450.0, 100.0, 0.8, 1.0)
    ms_sw = MarketSpec(P_star = 100.0, P0 = 95.0, eta = 0.15, lam = 0.6, p_floor = 1.0)
    m_sw = compose_buffered_cash_shared_market([spec_sw]; market_spec = ms_sw)
    r_sw = solve_buffered_cash_shared_market(m_sw; tspan = (0.0, 6.0), saveat = 0.05)
    ts_sw = Float64.(r_sw.sol.t)
    X_sw = Float64.(r_sw.sol[m_sw.fund_systems[1].portfolio.X])
    G_sw = Float64.(r_sw.sol[m_sw.fund_systems[1].funding.G])
    Xcrit_sw = spec_sw.Xmin .+ (spec_sw.kappa_c / spec_sw.kappa_x) .* G_sw
    panel_a = [
        (x = ts_sw, y = X_sw, color = "#0969da", label = "Cash X(t)", dash = ""),
        (x = ts_sw, y = Xcrit_sw, color = "#cf222e", label = "X_crit(t)", dash = "4,3"),
    ]

    # === E02: Feedback stability index R = (1-h)*N*lam/(h*P) with eta = 0 ===
    h0, N0, B0, P0, kc0 = 0.10, 100.0, 9000.0, 95.0, 0.8
    # R = (1-h)*N*lam/(h*P) = 1 => lam_crit = h*P / ((1-h)*N)
    lam_crit = h0 * P0 / ((1.0 - h0) * N0)
    e02_rows = ["R_target,lam,G0,dG_dt_initial,G_at_t1,term,R_final"]
    panel_b = NamedTuple[]
    palette = ["#1a7f37", "#0969da", "#cf222e"]
    for (idx, R_val) in enumerate((0.5, 1.0, 1.5))
        lam = R_val * lam_crit
        spec = BufferedCashFundSpec(:f1, h0, 0.0, N0, B0, 0.0, 0.0, kc0, 1.0)
        ms = MarketSpec(P_star = P0, P0 = P0, eta = 0.0, lam = lam, p_floor = 1.0)
        model = compose_buffered_cash_shared_market([spec]; market_spec = ms)
        res = solve_buffered_cash_shared_market(model; tspan = (0.0, 2.0), saveat = 0.02, stop_on = (:P_floor,))
        f1 = model.fund_systems[1]
        ts = Float64.(res.sol.t)
        Gv = Float64.(res.sol[f1.funding.G])
        Pv = Float64.(res.sol[model.market.P])
        Nv = Float64.(res.sol[f1.portfolio.N])
        dG0 = (Gv[2] - Gv[1]) / (ts[2] - ts[1])
        G_t1 = ts[end] >= 1.0 ? Gv[argmin(abs.(ts .- 1.0))] : Gv[end]
        R_end = (1.0 - h0) * Nv[end] * lam / (h0 * Pv[end])
        push!(e02_rows, @sprintf("%.2f,%.6f,%.2f,%.4f,%.2f,%s,%.4f", R_val, lam, Gv[1], dG0, G_t1, res.termination_reason, R_end))
        push!(panel_b, (x = ts, y = Gv, color = palette[idx], label = "R = $(R_val)", dash = idx == 2 ? "4,3" : ""))
    end
    write(joinpath(RESULTS_DIR, "e02_feedback_index.csv"), join(e02_rows, "\n") * "\n")

    # Also verify cash-vs-sale funding-gap identity (h = 0.10, repay 100, fixed P = 100)
    G_before = 900.0 - 0.90 * 1000.0 + 500.0 # G = 500
    G_after_cash = (900.0 - 100.0) - 0.90 * 1000.0 + 500.0
    G_after_sale = (900.0 - 100.0) - 0.90 * (1000.0 - 100.0) + 500.0
    @printf("E02 Cash vs Sale identity (h=0.10, ΔB=-100): ΔG_cash=%.1f, ΔG_sale=%.1f\n",
        G_after_cash - G_before, G_after_sale - G_before)

    # === E03: Critical boundary arrival times over (X0, r, h, lam) ===
    e03_rows = ["sweep,value,term,t_end,peak_G,min_P,peak_R"]
    panel_c_x = Float64[]
    panel_c_t = Float64[]
    for (name, vals) in (
        ("X0",  [200.0, 500.0, 1000.0, 1500.0]),
        ("r",   [0.01, 0.03, 0.05, 0.08]),
        ("h",   [0.06, 0.10, 0.14, 0.18]),
        ("lam", [0.10, 0.30, 0.60, 1.20]),
    )
        for v in vals
            X0 = name == "X0" ? v : 1000.0
            r  = name == "r"  ? v : 0.03
            h  = name == "h"  ? v : 0.10
            lm = name == "lam" ? v : 0.60
            spec = BufferedCashFundSpec(:f1, h, r, 100.0, 9000.0, X0, 0.0, 0.8, 1.0)
            ms = MarketSpec(P_star = 100.0, P0 = 95.0, eta = 0.15, lam = lm, p_floor = 1.0)
            model = compose_buffered_cash_shared_market([spec]; market_spec = ms)
            res = solve_buffered_cash_shared_market(model; tspan = (0.0, 15.0), saveat = 0.05)
            f1 = model.fund_systems[1]
            Gv = Float64.(res.sol[f1.funding.G])
            Pv = Float64.(res.sol[model.market.P])
            Nv = Float64.(res.sol[f1.portfolio.N])
            Rv = ((1.0 - h) .* Nv .* lm) ./ (h .* Pv)
            push!(e03_rows, @sprintf("%s,%.2f,%s,%.3f,%.2f,%.2f,%.4f", name, v, res.termination_reason, res.t_end, maximum(Gv), minimum(Pv), maximum(Rv)))
            if name == "r"
                push!(panel_c_x, v)
                push!(panel_c_t, res.t_end)
            end
        end
    end
    write(joinpath(RESULTS_DIR, "e03_critical_boundaries.csv"), join(e03_rows, "\n") * "\n")

    # === E04: Systemic spillover with tight buffer on fund_2 (contagion regime switch) ===
    n = 10
    base = default_fund_specs(n)
    ms10 = MarketSpec(P_star = 100.0, P0 = 95.0, eta = 0.15, lam = 0.6 / n, p_floor = 1.0)
    # fund_2 has tight cash buffer X0 = 400 (slightly above its own initial G2 ~ 450? use X0=500, Xmin=50)
    function make_het(f1_X0)
        return [
            BufferedCashFundSpec(
                f.name, f.h, 0.0, f.N0, f.B0,
                i == 1 ? f1_X0 : (i == 2 ? 400.0 : 1200.0),
                0.0, f.kappa, 1.0,
            )
            for (i, f) in enumerate(base)
        ]
    end
    fb = make_het(1200.0)
    fs = make_het(0.0)
    mb = compose_buffered_cash_shared_market(fb; market_spec = ms10)
    ms_mod = compose_buffered_cash_shared_market(fs; market_spec = ms10)
    rb = solve_buffered_cash_shared_market(mb; tspan = (0.0, 20.0), saveat = 0.05)
    rs = solve_buffered_cash_shared_market(ms_mod; tspan = (0.0, 20.0), saveat = 0.05)

    ts10 = Float64.(rs.sol.t)
    Pb = Float64.(rb.sol[mb.market.P]); Ps = Float64.(rs.sol[ms_mod.market.P])
    f2b = mb.fund_systems[2]; f2s = ms_mod.fund_systems[2]
    N2b = Float64.(rb.sol[f2b.portfolio.N]); N2s = Float64.(rs.sol[f2s.portfolio.N])
    E2b = Float64.(rb.sol[f2b.accounting.E]); E2s = Float64.(rs.sol[f2s.accounting.E])
    q2s = Float64.(rs.sol[f2s.liquidity.q])
    q_other = zeros(length(ts10))
    for i in 1:n
        i == 2 && continue
        q_other .+= Float64.(rs.sol[ms_mod.fund_systems[i].liquidity.q])
    end
    # Cross-agent transmission term on fund_2: (1-h2)*N2*lam*sum_{j != 2} q_j
    spill_term = (1.0 - fs[2].h) .* N2s .* ms10.lam .* q_other
    max_dP = maximum(abs.(Ps .- Pb))
    max_dN2 = maximum(abs.(N2s .- N2b))
    dE2_diff = (E2s[end] - E2s[1]) - (E2b[end] - E2b[1])

    e04_rows = [
        "case,term,min_P,max_dP,fund2_max_dN,fund2_dE_spillover,peak_transmission_term_Gdot,fund2_max_q",
        @sprintf("baseline_f1_X1200,%s,%.4f,0.0000,0.0000,0.0000,0.0000,%.4f",
            rb.termination_reason, minimum(Pb), maximum(Float64.(rb.sol[f2b.liquidity.q]))),
        @sprintf("shock_f1_X0,%s,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f",
            rs.termination_reason, minimum(Ps), max_dP, max_dN2, dE2_diff, maximum(spill_term), maximum(q2s)),
    ]
    write(joinpath(RESULTS_DIR, "e04_spillover.csv"), join(e04_rows, "\n") * "\n")

    # Panel D: Cross-agent transmission term & fund_2 selling rate under shock
    panel_d = [
        (x = ts10, y = spill_term, color = "#cf222e", label = "Spillover → dG2/dt", dash = ""),
        (x = ts10, y = 100.0 .* (Pb .- Ps), color = "#0969da", label = "100 × ΔP(t)", dash = "4,3"),
    ]
    panel_c = [
        (x = panel_c_x, y = panel_c_t, color = "#8250df", label = "t_cash(r)", dash = ""),
    ]

    svg_path = joinpath(RESULTS_DIR, "fig_regime_analysis.svg")
    open(svg_path, "w") do io
        println(io, "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"1040\" height=\"660\" viewBox=\"0 0 1040 660\" font-family=\"ui-sans-serif, system-ui, -apple-system, sans-serif\">")
        println(io, "<rect width=\"1040\" height=\"660\" fill=\"#f6f8fa\"/>")
        println(io, "<text x=\"520\" y=\"30\" font-size=\"17\" font-weight=\"700\" fill=\"#1f2328\" text-anchor=\"middle\">VerityEngine V01-E: Regime Dynamics, Stability Index R, Boundaries &amp; Spillover</text>")
        _svg_panel(io, "A. E01 Switching Surface: X(t) vs X_crit(t)", "Model Time t", "Currency", 75, 72, 410, 230, panel_a; xmin = 0.0, xmax = ts_sw[end])
        _svg_panel(io, "B. E02 Funding Gap G(t) Across R = (1-h)Nλ/(hP)", "Model Time t", "Shortfall G(t)", 575, 72, 410, 230, panel_b; xmin = 0.0, xmax = 2.0)
        _svg_panel(io, "C. E03 Cash-Shortfall Arrival Time vs Rate r", "Financing Rate r", "Arrival Time t", 75, 376, 410, 230, panel_c; xmin = 0.01, xmax = 0.08, ymin = 0.0)
        _svg_panel(io, "D. E04 Cross-Agent Transmission to fund_2", "Model Time t", "Pressure / 100×ΔP", 575, 376, 410, 230, panel_d; xmin = 0.0, xmax = 10.0)
        println(io, "</svg>")
    end

    println("=== E01 Jacobian Verification ===\n" * join(e01_rows, "\n"))
    println("\n=== E02 Feedback Stability Index R ===\n" * join(e02_rows, "\n"))
    println("\n=== E03 Critical Boundaries ===\n" * join(e03_rows, "\n"))
    println("\n=== E04 Systemic Spillover ===\n" * join(e04_rows, "\n"))
    println("\nWrote SVG: $svg_path")
end

main()
