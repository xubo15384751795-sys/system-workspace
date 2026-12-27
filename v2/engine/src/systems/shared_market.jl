# Composed financial system: n heterogeneous leveraged funds sharing one market.

"""
    FundSpec(name, h, kappa, r, N0, B0)

Heterogeneous parameter specification for one fund agent.
"""
struct FundSpec
    name::Symbol
    h::Float64
    kappa::Float64
    r::Float64
    N0::Float64
    B0::Float64
end

"""
    default_fund_specs(n::Int) -> Vector{FundSpec}

Deterministic heterogeneous fund parameter generator matching MechanismLab E07.
"""
function default_fund_specs(n::Int)
    return [
        FundSpec(
            Symbol("fund_", k + 1),
            0.10 + 0.004 * (k % 10),
            0.8 + 0.05 * (k % 9),
            0.03 + 0.002 * (k % 6),
            100.0 + 5.0 * (k % 5),
            9000.0 + 250.0 * (k % 5),
        )
        for k in 0:(n - 1)
    ]
end

"""
    build_fund(; name, spec, funding_builder = build_funding, include_accounting = false) -> System

Compose one `Funding` subsystem and one `Portfolio` subsystem under a single
agent namespace `name`. Swapping `funding_builder` replaces only this agent's
funding mechanism without touching any other agent or market equations.

When `include_accounting = true`, attaches a purely algebraic `accounting`
balance-sheet subsystem with explicit simplified-model assumption `X = 0`
(no cash holdings, interest flow, or transaction fees). Dynamic states remain
unchanged (`N` and `B`).
"""
function build_fund(;
    name::Symbol,
    spec::FundSpec,
    funding_builder = build_funding,
    include_accounting::Bool = false,
)
    funding = funding_builder(name = :funding, h = spec.h, r = spec.r)
    portfolio = build_portfolio(
        name = :portfolio,
        kappa = spec.kappa,
        N0 = spec.N0,
        B0 = spec.B0,
    )
    @variables P(t) q(t)
    eqs = [
        funding.P ~ P,
        portfolio.P ~ P,
        funding.N ~ portfolio.N,
        funding.B ~ portfolio.B,
        portfolio.G ~ funding.G,
        q ~ portfolio.q,
    ]
    if include_accounting
        accounting = build_accounting(name = :accounting)
        append!(
            eqs,
            [
                accounting.P ~ P,
                accounting.N ~ portfolio.N,
                accounting.B ~ portfolio.B,
                accounting.X ~ 0.0,
            ],
        )
        return compose(System(eqs, t, [P, q], []; name = name), funding, portfolio, accounting)
    end
    return compose(System(eqs, t, [P, q], []; name = name), funding, portfolio)
end

"""
Container holding the raw and `mtkcompile`-compiled financial system along with
handles to its namespaced subsystems for direct symbolic indexing.
"""
struct ComposedFinancialModel
    raw::System
    compiled::System
    funds::Vector{System}
    market::System
    market_spec::MarketSpec
    raw_equations::Int
    raw_unknowns::Int
    compiled_equations::Int
    compiled_unknowns::Int
    compiled_observed::Int
    compiled_parameters::Int
end

"""
    build_shared_market(funds; market_spec, funding_builders, include_accounting, name) -> System

Construct the uncompiled hierarchical ModelingToolkit `System` connecting
`length(funds)` heterogeneous fund instances to one shared `Market`. Callers may
inspect raw equations, unknowns, and parameters before calling `mtkcompile`.
"""
function build_shared_market(
    funds::AbstractVector{FundSpec};
    market_spec::MarketSpec = MarketSpec(lam = 0.6 / length(funds)),
    funding_builders = nothing,
    include_accounting::Bool = false,
    name::Symbol = :financial_system,
)
    raw, _, _ = _build_shared_market_parts(
        funds;
        market_spec = market_spec,
        funding_builders = funding_builders,
        include_accounting = include_accounting,
        name = name,
    )
    return raw
end

function _build_shared_market_parts(
    funds::AbstractVector{FundSpec};
    market_spec::MarketSpec,
    funding_builders,
    include_accounting::Bool,
    name::Symbol,
)
    n = length(funds)
    n >= 1 || throw(ArgumentError("At least one FundSpec is required"))
    builders = funding_builders === nothing ? fill(build_funding, n) : funding_builders
    length(builders) == n || throw(ArgumentError("funding_builders length must match funds"))

    fund_systems = System[
        build_fund(
            name = funds[i].name,
            spec = funds[i],
            funding_builder = builders[i],
            include_accounting = include_accounting,
        )
        for i in 1:n
    ]
    market = build_market(name = :market, spec = market_spec)

    coupling_eqs = Equation[f.P ~ market.P for f in fund_systems]
    push!(coupling_eqs, market.q_total ~ sum(f.q for f in fund_systems))

    raw = compose(System(coupling_eqs, t; name = name), [fund_systems..., market])
    return raw, fund_systems, market
end

"""
    compose_financial_system(funds; market_spec, funding_builders, include_accounting, name) -> ComposedFinancialModel

Convenience wrapper that builds the shared-market system via
`build_shared_market` and compiles it directly with `mtkcompile`.
"""
function compose_financial_system(
    funds::AbstractVector{FundSpec};
    market_spec::MarketSpec = MarketSpec(lam = 0.6 / length(funds)),
    funding_builders = nothing,
    include_accounting::Bool = false,
    name::Symbol = :financial_system,
)
    raw, fund_systems, market = _build_shared_market_parts(
        funds;
        market_spec = market_spec,
        funding_builders = funding_builders,
        include_accounting = include_accounting,
        name = name,
    )
    compiled = mtkcompile(raw)

    return ComposedFinancialModel(
        raw,
        compiled,
        fund_systems,
        market,
        market_spec,
        length(equations(raw)),
        length(unknowns(raw)),
        length(equations(compiled)),
        length(unknowns(compiled)),
        length(observed(compiled)),
        length(parameters(compiled)),
    )
end

"""
Return the index of symbolic variable `sym` inside `unknowns(sys)` using native
symbolic equality (`isequal`) rather than string matching.
"""
function _unknown_index(sys::System, sym)
    return findfirst(isequal(sym), unknowns(sys))
end

"""
Sparse structural Jacobian report produced symbolically from `mtkcompile(sys)`.

Stores only sparse structural indices and row non-zero counts (no dense matrix
allocation and no model-specific expected non-zero formula).
"""
struct StructuralJacobianReport
    rows::Int
    cols::Int
    nnz::Int
    total_entries::Int
    density::Float64
    row_nnz::Vector{Int}
    row_indices::Vector{Int}
    col_indices::Vector{Int}
    unknowns::Vector{Any}
end

"""
    analyze_structural_jacobian(model::ComposedFinancialModel) -> StructuralJacobianReport

Compute the symbolic structural Jacobian via `ModelingToolkit.calculate_jacobian`
with `sparse = true` and return sparse sparsity metrics without converting to a
dense mask.
"""
function analyze_structural_jacobian(model::ComposedFinancialModel)
    sys = model.compiled
    J = calculate_jacobian(sys; sparse = true)
    nrows, ncols = size(J)
    rows_nz, cols_nz, _ = findnz(J)

    row_counts = zeros(Int, nrows)
    for r in rows_nz
        row_counts[r] += 1
    end
    nnz_val = length(rows_nz)
    total = nrows * ncols

    return StructuralJacobianReport(
        nrows,
        ncols,
        nnz_val,
        total,
        total == 0 ? 0.0 : nnz_val / total,
        row_counts,
        rows_nz,
        cols_nz,
        Any[u for u in unknowns(sys)],
    )
end

"""
Output of `solve_financial_system`, wrapping the native SciML ODE solution,
classified terminal reason (`"horizon"`, `"P_floor"`, or `"solver_failure"`),
native SciML `retcode`, and actual terminal time `t_end`.
"""
struct SimulationResult{S,R}
    model::ComposedFinancialModel
    sol::S
    termination_reason::String
    retcode::R
    t_end::Float64
end

"""
    solve_financial_system(model; tspan = (0.0, 30.0), solver = Tsit5(),
                           reltol = 1e-9, abstol = 1e-11, saveat = 0.1,
                           maxiters = 100_000) -> SimulationResult

Solve the compiled financial system with SciML adaptive integration and a native
`ContinuousCallback` enforcing `market.P >= model.market_spec.p_floor`.

Uses native symbolic indexing (`isequal(model.market.P)`) to locate the price
state and classifies termination from the callback flag, SciML `retcode`, and
actual terminal time `sol.t[end]`.
"""
function solve_financial_system(
    model::ComposedFinancialModel;
    tspan::Tuple{Float64,Float64} = (0.0, 30.0),
    solver = Tsit5(),
    reltol::Float64 = 1e-9,
    abstol::Float64 = 1e-11,
    saveat::Float64 = 0.1,
    maxiters::Int = 100_000,
)
    tspan[2] >= tspan[1] || throw(ArgumentError("tspan must satisfy tspan[2] >= tspan[1]"))
    p_floor = model.market_spec.p_floor
    (isfinite(p_floor) && p_floor > 0.0) ||
        throw(ArgumentError("market_spec.p_floor must be finite and strictly positive when dividing by P"))
    (isfinite(model.market_spec.P0) && model.market_spec.P0 > p_floor) ||
        throw(ArgumentError("Initial price market_spec.P0 must be finite and exceed market_spec.p_floor"))

    price_idx = _unknown_index(model.compiled, model.market.P)
    price_idx === nothing && error("Could not locate symbolic state market.P in compiled unknowns")

    event_triggered = Ref(false)
    cb = ContinuousCallback(
        (u, _t, _integrator) -> u[price_idx] - p_floor,
        integrator -> begin
            event_triggered[] = true
            terminate!(integrator)
        end;
        rootfind = true,
        save_positions = (true, false),
    )

    prob = ODEProblem(model.compiled, [], tspan)
    sol = solve(
        prob,
        solver;
        reltol = reltol,
        abstol = abstol,
        saveat = saveat,
        maxiters = maxiters,
        callback = cb,
    )

    t_end = Float64(sol.t[end])
    horizon_tol = max(1e-9, 1e-9 * abs(tspan[2] - tspan[1]))
    reason = if event_triggered[]
        "P_floor"
    elseif SciMLBase.successful_retcode(sol) && isapprox(t_end, tspan[2]; rtol = 0.0, atol = horizon_tol)
        "horizon"
    else
        "solver_failure"
    end

    return SimulationResult(model, sol, reason, sol.retcode, t_end)
end
