# Financial entity systems with explicit cash stock, borrowing/repayment flows,
# single-source financing cost (`funding.cost -> portfolio.interest`),
# optional cash-buffer liquidity feedback, and boundary distinction.

"""
    CashFundSpec(name, h, kappa, r, N0, B0, X0)

Parameter bundle for a cash-bearing financial entity.

Units (per unit of model time `t`):
- `h` [dimensionless]: collateral haircut (`0 <= h <= 1`)
- `kappa` [1/time]: liquidation intensity (`>= 0`)
- `r` [1/time]: single financing interest rate (owned by `funding.r_p`, `>= 0`)
- `N0` [units]: initial security holdings (`>= 0`)
- `B0` [currency]: initial debt principal (`>= 0`)
- `X0` [currency]: initial cash balance (`>= 0`)
"""
struct CashFundSpec
    name::Symbol
    h::Float64
    kappa::Float64
    r::Float64
    N0::Float64
    B0::Float64
    X0::Float64
end

"""
    BufferedCashFundSpec(name, h, r, N0, B0, X0, Xmin, kappa_c, kappa_x)

Parameter bundle for a cash-bearing entity with cash-buffer liquidity feedback
(`b = 0`, `c = 0`):

- `Xmin` [currency]: minimum cash reserve buffer (`>= 0`)
- `kappa_c` [1/time]: funding-shortfall curing intensity (`>= 0`)
- `kappa_x` [1/time]: available-cash deployment intensity (`>= 0`)
"""
struct BufferedCashFundSpec
    name::Symbol
    h::Float64
    r::Float64
    N0::Float64
    B0::Float64
    X0::Float64
    Xmin::Float64
    kappa_c::Float64
    kappa_x::Float64
end

"""
Single-source-of-truth container pairing an uncompiled and `mtkcompile`-compiled
buffered shared-market system with the exact `funds` and `market_spec` used to
build it, eliminating duplicate parameter passing between build and solve.
"""
struct BufferedSharedMarketModel
    raw::System
    compiled::System
    funds::Vector{BufferedCashFundSpec}
    fund_systems::Vector{System}
    market::System
    market_spec::MarketSpec
end

function _validate_initial_stocks(N0::Float64, B0::Float64, X0::Float64, r::Float64)
    (isfinite(N0) && N0 >= 0.0) || throw(ArgumentError("Initial holdings N0 must be finite and non-negative"))
    (isfinite(B0) && B0 >= 0.0) || throw(ArgumentError("Initial debt B0 must be finite and non-negative"))
    (isfinite(X0) && X0 >= 0.0) || throw(ArgumentError("Initial cash X0 must be finite and non-negative"))
    (isfinite(r) && r >= 0.0) || throw(ArgumentError("Financing rate r must be finite and non-negative"))
    return nothing
end

function _validate_market_price_domain(ms::MarketSpec)
    (isfinite(ms.p_floor) && ms.p_floor > 0.0) ||
        throw(ArgumentError("market_spec.p_floor must be finite and strictly positive when dividing by P"))
    (isfinite(ms.P0) && ms.P0 > ms.p_floor) ||
        throw(ArgumentError("Initial price market_spec.P0 must be finite and exceed market_spec.p_floor"))
    return nothing
end

"""
    build_cash_fund(; name, spec, funding_builder = build_funding) -> System

Compose `funding`, `portfolio` (`build_cash_portfolio`), and `accounting`
(`build_accounting`) under namespace `name` without duplicating dynamic states.

`portfolio.interest` is bound directly to `funding.cost`, so there is exactly
one financing rate parameter (`funding.r_p`) per financial entity.
"""
function build_cash_fund(;
    name::Symbol,
    spec::CashFundSpec,
    funding_builder = build_funding,
)
    _validate_initial_stocks(spec.N0, spec.B0, spec.X0, spec.r)
    (isfinite(spec.kappa) && spec.kappa >= 0.0) ||
        throw(ArgumentError("Liquidation intensity kappa must be finite and non-negative"))
    funding = funding_builder(name = :funding, h = spec.h, r = spec.r)
    portfolio = build_cash_portfolio(
        name = :portfolio,
        N0 = spec.N0,
        B0 = spec.B0,
        X0 = spec.X0,
    )
    accounting = build_accounting(name = :accounting)

    @variables P(t) q(t) b(t) m(t) c(t)
    eqs = [
        funding.P ~ P,
        funding.N ~ portfolio.N,
        funding.B ~ portfolio.B,
        portfolio.interest ~ funding.cost,
        accounting.P ~ P,
        accounting.N ~ portfolio.N,
        accounting.B ~ portfolio.B,
        accounting.X ~ portfolio.X,
        portfolio.P ~ P,
        portfolio.q ~ q,
        portfolio.b ~ b,
        portfolio.m ~ m,
        portfolio.c ~ c,
    ]
    return compose(
        System(eqs, t, [P, q, b, m, c], []; name = name),
        funding,
        portfolio,
        accounting,
    )
end

"""
    build_buffered_cash_fund(; name, spec, funding_builder = build_funding, p_min = 1e-6) -> System

Compose `funding`, `portfolio` (`build_cash_portfolio`), `accounting`, and
`liquidity` (`build_cash_buffer_liquidity`) under namespace `name`.
"""
function build_buffered_cash_fund(;
    name::Symbol,
    spec::BufferedCashFundSpec,
    funding_builder = build_funding,
    p_min::Float64 = 1e-6,
)
    _validate_initial_stocks(spec.N0, spec.B0, spec.X0, spec.r)
    (isfinite(spec.Xmin) && spec.Xmin >= 0.0) || throw(ArgumentError("Xmin must be finite and non-negative"))
    (isfinite(spec.kappa_c) && spec.kappa_c >= 0.0) || throw(ArgumentError("kappa_c must be finite and non-negative"))
    (isfinite(spec.kappa_x) && spec.kappa_x >= 0.0) || throw(ArgumentError("kappa_x must be finite and non-negative"))
    (isfinite(p_min) && p_min > 0.0) || throw(ArgumentError("p_min must be finite and strictly positive"))

    funding = funding_builder(name = :funding, h = spec.h, r = spec.r)
    portfolio = build_cash_portfolio(
        name = :portfolio,
        N0 = spec.N0,
        B0 = spec.B0,
        X0 = spec.X0,
    )
    accounting = build_accounting(name = :accounting)
    liquidity = build_cash_buffer_liquidity(
        name = :liquidity,
        Xmin = spec.Xmin,
        kappa_c = spec.kappa_c,
        kappa_x = spec.kappa_x,
        p_min = p_min,
    )

    @variables P(t) q(t)
    eqs = [
        funding.P ~ P,
        funding.N ~ portfolio.N,
        funding.B ~ portfolio.B,
        portfolio.interest ~ funding.cost,
        accounting.P ~ P,
        accounting.N ~ portfolio.N,
        accounting.B ~ portfolio.B,
        accounting.X ~ portfolio.X,
        liquidity.P ~ P,
        liquidity.N ~ portfolio.N,
        liquidity.X ~ portfolio.X,
        liquidity.G ~ funding.G,
        portfolio.P ~ P,
        portfolio.q ~ liquidity.q,
        portfolio.b ~ 0.0,
        portfolio.m ~ liquidity.m,
        portfolio.c ~ 0.0,
        q ~ liquidity.q,
    ]
    return compose(
        System(eqs, t, [P, q], []; name = name),
        funding,
        portfolio,
        accounting,
        liquidity,
    )
end

"""
    build_cash_shared_market(funds; market_spec, funding_builders, name) -> System

Original V01-C liquidation-closure shared-market system (`b = 0`, `m = P * q`,
`c = 0`), retained unchanged as the numerical reference model.
"""
function build_cash_shared_market(
    funds::AbstractVector{CashFundSpec};
    market_spec::MarketSpec = MarketSpec(lam = 0.6 / length(funds)),
    funding_builders = nothing,
    name::Symbol = :cash_financial_system,
)
    n = length(funds)
    n >= 1 || throw(ArgumentError("At least one CashFundSpec is required"))
    _validate_market_price_domain(market_spec)

    builders = funding_builders === nothing ? fill(build_funding, n) : funding_builders
    length(builders) == n || throw(ArgumentError("funding_builders length must match funds"))

    fund_systems = System[]
    coupling_eqs = Equation[]
    market = build_market(name = :market, spec = market_spec)

    for i in 1:n
        spec = funds[i]
        f = build_cash_fund(name = spec.name, spec = spec, funding_builder = builders[i])
        push!(fund_systems, f)
        append!(
            coupling_eqs,
            [
                f.P ~ market.P,
                f.q ~ ifelse((f.portfolio.N > 0.0) & (f.funding.G > 0.0), spec.kappa * f.funding.G / f.P, 0.0),
                f.b ~ 0.0,
                f.m ~ f.P * f.q,
                f.c ~ 0.0,
            ],
        )
    end
    push!(coupling_eqs, market.q_total ~ sum(f.q for f in fund_systems))

    return compose(System(coupling_eqs, t; name = name), [fund_systems..., market])
end

function _build_buffered_parts(
    funds::AbstractVector{BufferedCashFundSpec};
    market_spec::MarketSpec,
    funding_builders,
    name::Symbol,
)
    n = length(funds)
    n >= 1 || throw(ArgumentError("At least one BufferedCashFundSpec is required"))
    _validate_market_price_domain(market_spec)

    builders = funding_builders === nothing ? fill(build_funding, n) : funding_builders
    length(builders) == n || throw(ArgumentError("funding_builders length must match funds"))

    fund_systems = System[
        build_buffered_cash_fund(
            name = funds[i].name,
            spec = funds[i],
            funding_builder = builders[i],
            p_min = market_spec.p_floor,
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
    build_buffered_cash_shared_market(funds; market_spec, funding_builders, name) -> System

Construct the uncompiled `System` connecting `length(funds)` cash-buffered
entities (`build_buffered_cash_fund`) to one shared `Market`.
"""
function build_buffered_cash_shared_market(
    funds::AbstractVector{BufferedCashFundSpec};
    market_spec::MarketSpec = MarketSpec(lam = 0.6 / length(funds)),
    funding_builders = nothing,
    name::Symbol = :buffered_cash_financial_system,
)
    raw, _, _ = _build_buffered_parts(
        funds;
        market_spec = market_spec,
        funding_builders = funding_builders,
        name = name,
    )
    return raw
end

"""
    compose_buffered_cash_shared_market(funds; market_spec, funding_builders, name) -> BufferedSharedMarketModel

Build and compile a buffered cash shared-market system into a single-source-of-truth
`BufferedSharedMarketModel` so `solve_buffered_cash_shared_market(model)` cannot
drift from the build-time `funds` or `market_spec`.
"""
function compose_buffered_cash_shared_market(
    funds::AbstractVector{BufferedCashFundSpec};
    market_spec::MarketSpec = MarketSpec(lam = 0.6 / length(funds)),
    funding_builders = nothing,
    name::Symbol = :buffered_cash_financial_system,
)
    raw, fund_systems, market = _build_buffered_parts(
        funds;
        market_spec = market_spec,
        funding_builders = funding_builders,
        name = name,
    )
    compiled = mtkcompile(raw)
    return BufferedSharedMarketModel(raw, compiled, collect(funds), fund_systems, market, market_spec)
end

"""
Summary of financial boundary conditions observed along a cash-entity run.

Boundary semantics:
- `collateral_shortfall`: funding shortfall `G > 0` (non-terminal pressure state)
- `zero_cash_balance`: stock reached `X <= stock_tol` (valid when net outflow `D(X) >= -flow_tol`)
- `cash_payment_shortfall`: payment feasibility boundary (`X` crossed below `0`,
  or `X <= stock_tol` with strictly negative net cash flow `D(X) < -flow_tol`)
- `equity_exhausted`: solvency boundary (`E <= stock_tol`)
- `holding_exhausted`: normal position-exit boundary (`N <= stock_tol`)
- `debt_repaid`: normal debt-payoff completion (`B <= stock_tol`)
"""
struct CashBoundaryStatus
    collateral_shortfall::Bool
    zero_cash_balance::Bool
    cash_payment_shortfall::Bool
    equity_exhausted::Bool
    holding_exhausted::Bool
    debt_repaid::Bool
end

"""
Output of `solve_cash_entity`, pairing the native SciML solution with
termination reason, native `retcode`, `t_end`, and observed boundary status.
"""
struct CashSimulationResult{S,R}
    sol::S
    termination_reason::String
    retcode::R
    t_end::Float64
    boundaries::CashBoundaryStatus
end

"""
Output of `solve_buffered_cash_shared_market`, holding the shared-market
solution, termination reason, native `retcode`, `t_end`, triggering fund name
(or `nothing`), and per-fund `CashBoundaryStatus`.
"""
struct BufferedMarketResult{S,R}
    sol::S
    termination_reason::String
    retcode::R
    t_end::Float64
    triggered_fund::Union{Nothing,Symbol}
    boundaries::Dict{Symbol,CashBoundaryStatus}
end

function _trial_getter(sys::System, sym)
    idx = findfirst(isequal(sym), unknowns(sys))
    if idx !== nothing
        return (u, _p, _t) -> Float64(u[idx])
    end
    obs_fn = ModelingToolkit.build_explicit_observed_function(sys, sym)
    return (u, p, t_val) -> Float64(obs_fn(u, p, t_val))
end

function _net_cash_flow_getter(sys::System, entity::System)
    gP = _trial_getter(sys, entity.portfolio.P)
    gq = _trial_getter(sys, entity.portfolio.q)
    gb = _trial_getter(sys, entity.portfolio.b)
    gm = _trial_getter(sys, entity.portfolio.m)
    gi = _trial_getter(sys, entity.portfolio.interest)
    gc = _trial_getter(sys, entity.portfolio.c)
    return (u, p, t_val) ->
        gP(u, p, t_val) * gq(u, p, t_val) + gb(u, p, t_val) - gm(u, p, t_val) -
        gi(u, p, t_val) - gc(u, p, t_val)
end

function _evaluate_entity_boundaries(
    sol,
    entity::System;
    cash_shortfall_triggered::Bool = false,
    equity_triggered::Bool = false,
    holding_triggered::Bool = false,
    debt_triggered::Bool = false,
    stock_tol::Float64 = 1e-9,
    flow_tol::Float64 = 1e-9,
)
    G_v = Float64.(sol[entity.funding.G])
    X_v = Float64.(sol[entity.portfolio.X])
    E_v = Float64.(sol[entity.accounting.E])
    N_v = Float64.(sol[entity.portfolio.N])
    B_v = Float64.(sol[entity.portfolio.B])

    P_v = Float64.(sol[entity.portfolio.P])
    q_v = Float64.(sol[entity.portfolio.q])
    b_v = Float64.(sol[entity.portfolio.b])
    m_v = Float64.(sol[entity.portfolio.m])
    i_v = Float64.(sol[entity.portfolio.interest])
    c_v = Float64.(sol[entity.portfolio.c])
    dX_v = P_v .* q_v .+ b_v .- m_v .- i_v .- c_v

    zero_cash = cash_shortfall_triggered || any(<=(stock_tol), X_v)
    payment_shortfall =
        cash_shortfall_triggered ||
        any(<(-stock_tol), X_v) ||
        any(k -> X_v[k] <= stock_tol && dX_v[k] < -flow_tol, eachindex(X_v))

    return CashBoundaryStatus(
        any(>(stock_tol), G_v),
        zero_cash,
        payment_shortfall,
        equity_triggered || any(<=(stock_tol), E_v),
        holding_triggered || any(<=(stock_tol), N_v),
        debt_triggered || any(<=(stock_tol), B_v),
    )
end

"""
    solve_cash_entity(compiled, entity; tspan, solver = Tsit5(), reltol = 1e-9,
                      abstol = 1e-11, saveat = 0.1, maxiters = 100_000,
                      stop_on = (:cash_payment_shortfall, :equity_exhausted, :holding_exhausted, :debt_repaid),
                      stock_tol = 1e-9, flow_tol = 1e-9) -> CashSimulationResult

Solve a compiled system containing a single `build_cash_fund` or
`build_buffered_cash_fund` instance (`entity`), using separate tolerances for
stock balances (`stock_tol` [currency/units]) and cash-flow rates (`flow_tol`
[currency/time]).
"""
function solve_cash_entity(
    compiled::System,
    entity::System;
    tspan::Tuple{Float64,Float64} = (0.0, 10.0),
    solver = Tsit5(),
    reltol::Float64 = 1e-9,
    abstol::Float64 = 1e-11,
    saveat::Float64 = 0.1,
    maxiters::Int = 100_000,
    stop_on::Tuple = (:cash_payment_shortfall, :equity_exhausted, :holding_exhausted, :debt_repaid),
    stock_tol::Float64 = 1e-9,
    flow_tol::Float64 = 1e-9,
)
    tspan[2] >= tspan[1] || throw(ArgumentError("tspan must satisfy tspan[2] >= tspan[1]"))
    (isfinite(stock_tol) && stock_tol >= 0.0) || throw(ArgumentError("stock_tol must be finite and non-negative"))
    (isfinite(flow_tol) && flow_tol >= 0.0) || throw(ArgumentError("flow_tol must be finite and non-negative"))

    prob = ODEProblem(compiled, [], tspan)
    gX = _trial_getter(compiled, entity.portfolio.X)
    gdX = _net_cash_flow_getter(compiled, entity)

    X0_val = gX(prob.u0, prob.p, tspan[1])
    dX0_val = gdX(prob.u0, prob.p, tspan[1])
    if (:cash_payment_shortfall in stop_on) && X0_val <= stock_tol && dX0_val < -flow_tol
        sol0 = solve(ODEProblem(compiled, [], (tspan[1], tspan[1])), solver)
        boundaries = CashBoundaryStatus(
            Float64(sol0[entity.funding.G][1]) > stock_tol,
            true,
            true,
            Float64(sol0[entity.accounting.E][1]) <= stock_tol,
            Float64(sol0[entity.portfolio.N][1]) <= stock_tol,
            Float64(sol0[entity.portfolio.B][1]) <= stock_tol,
        )
        return CashSimulationResult(sol0, "cash_payment_shortfall", sol0.retcode, tspan[1], boundaries)
    end

    event_reason = Ref("")
    cbs = ContinuousCallback[]

    function _add_downward_cb!(sym, label::String)
        if Symbol(label) in stop_on
            getter = _trial_getter(compiled, sym)
            push!(
                cbs,
                ContinuousCallback(
                    (u, t_val, integrator) -> getter(u, integrator.p, t_val),
                    nothing,
                    integrator -> begin
                        if isempty(event_reason[])
                            event_reason[] = label
                        end
                        terminate!(integrator)
                    end;
                    rootfind = true,
                    save_positions = (true, false),
                ),
            )
        end
    end

    _add_downward_cb!(entity.portfolio.X, "cash_payment_shortfall")
    _add_downward_cb!(entity.accounting.E, "equity_exhausted")
    _add_downward_cb!(entity.portfolio.N, "holding_exhausted")
    _add_downward_cb!(entity.portfolio.B, "debt_repaid")

    cb = isempty(cbs) ? nothing : CallbackSet(cbs...)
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
    reason = if !isempty(event_reason[])
        event_reason[]
    elseif SciMLBase.successful_retcode(sol) && isapprox(t_end, tspan[2]; rtol = 0.0, atol = horizon_tol)
        "horizon"
    else
        "solver_failure"
    end

    boundaries = _evaluate_entity_boundaries(
        sol,
        entity;
        cash_shortfall_triggered = (event_reason[] == "cash_payment_shortfall"),
        equity_triggered = (event_reason[] == "equity_exhausted"),
        holding_triggered = (event_reason[] == "holding_exhausted"),
        debt_triggered = (event_reason[] == "debt_repaid"),
        stock_tol = stock_tol,
        flow_tol = flow_tol,
    )

    return CashSimulationResult(sol, reason, sol.retcode, t_end, boundaries)
end

"""
    solve_buffered_cash_shared_market(model::BufferedSharedMarketModel; ...) -> BufferedMarketResult

Solve a `BufferedSharedMarketModel` using the exact `funds` and `market_spec`
stored on `model` (single source of truth). Uses separate `stock_tol` and
`flow_tol` tolerances and strictly positive `p_floor` protection.
"""
function solve_buffered_cash_shared_market(
    model::BufferedSharedMarketModel;
    tspan::Tuple{Float64,Float64} = (0.0, 30.0),
    solver = Tsit5(),
    reltol::Float64 = 1e-9,
    abstol::Float64 = 1e-11,
    saveat::Float64 = 0.1,
    maxiters::Int = 100_000,
    stop_on::Tuple = (:P_floor, :cash_payment_shortfall),
    stock_tol::Float64 = 1e-9,
    flow_tol::Float64 = 1e-9,
)
    tspan[2] >= tspan[1] || throw(ArgumentError("tspan must satisfy tspan[2] >= tspan[1]"))
    (isfinite(stock_tol) && stock_tol >= 0.0) || throw(ArgumentError("stock_tol must be finite and non-negative"))
    (isfinite(flow_tol) && flow_tol >= 0.0) || throw(ArgumentError("flow_tol must be finite and non-negative"))
    _validate_market_price_domain(model.market_spec)

    compiled = model.compiled
    prob = ODEProblem(compiled, [], tspan)

    if :cash_payment_shortfall in stop_on
        for (spec, ent) in zip(model.funds, model.fund_systems)
            gX = _trial_getter(compiled, ent.portfolio.X)
            gdX = _net_cash_flow_getter(compiled, ent)
            if gX(prob.u0, prob.p, tspan[1]) <= stock_tol &&
               gdX(prob.u0, prob.p, tspan[1]) < -flow_tol
                sol0 = solve(ODEProblem(compiled, [], (tspan[1], tspan[1])), solver)
                boundaries = Dict{Symbol,CashBoundaryStatus}()
                for (s2, e2) in zip(model.funds, model.fund_systems)
                    boundaries[s2.name] = _evaluate_entity_boundaries(
                        sol0,
                        e2;
                        cash_shortfall_triggered = (s2.name == spec.name),
                        stock_tol = stock_tol,
                        flow_tol = flow_tol,
                    )
                end
                return BufferedMarketResult(
                    sol0,
                    "cash_payment_shortfall",
                    sol0.retcode,
                    tspan[1],
                    spec.name,
                    boundaries,
                )
            end
        end
    end

    event_reason = Ref("")
    triggered_fund = Ref{Union{Nothing,Symbol}}(nothing)
    cbs = ContinuousCallback[]

    if :P_floor in stop_on
        gP = _trial_getter(compiled, model.market.P)
        p_floor = model.market_spec.p_floor
        push!(
            cbs,
            ContinuousCallback(
                (u, t_val, integrator) -> gP(u, integrator.p, t_val) - p_floor,
                nothing,
                integrator -> begin
                    if isempty(event_reason[])
                        event_reason[] = "P_floor"
                        triggered_fund[] = nothing
                    end
                    terminate!(integrator)
                end;
                rootfind = true,
                save_positions = (true, false),
            ),
        )
    end

    for (spec, ent) in zip(model.funds, model.fund_systems)
        for (sym, label) in (
            (ent.portfolio.X, "cash_payment_shortfall"),
            (ent.accounting.E, "equity_exhausted"),
            (ent.portfolio.N, "holding_exhausted"),
            (ent.portfolio.B, "debt_repaid"),
        )
            if Symbol(label) in stop_on
                getter = _trial_getter(compiled, sym)
                fname = spec.name
                push!(
                    cbs,
                    ContinuousCallback(
                        (u, t_val, integrator) -> getter(u, integrator.p, t_val),
                        nothing,
                        integrator -> begin
                            if isempty(event_reason[])
                                event_reason[] = label
                                triggered_fund[] = fname
                            end
                            terminate!(integrator)
                        end;
                        rootfind = true,
                        save_positions = (true, false),
                    ),
                )
            end
        end
    end

    cb = isempty(cbs) ? nothing : CallbackSet(cbs...)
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
    reason = if !isempty(event_reason[])
        event_reason[]
    elseif SciMLBase.successful_retcode(sol) && isapprox(t_end, tspan[2]; rtol = 0.0, atol = horizon_tol)
        "horizon"
    else
        "solver_failure"
    end

    boundaries = Dict{Symbol,CashBoundaryStatus}()
    for (spec, ent) in zip(model.funds, model.fund_systems)
        tf = (triggered_fund[] == spec.name)
        boundaries[spec.name] = _evaluate_entity_boundaries(
            sol,
            ent;
            cash_shortfall_triggered = tf && event_reason[] == "cash_payment_shortfall",
            equity_triggered = tf && event_reason[] == "equity_exhausted",
            holding_triggered = tf && event_reason[] == "holding_exhausted",
            debt_triggered = tf && event_reason[] == "debt_repaid",
            stock_tol = stock_tol,
            flow_tol = flow_tol,
        )
    end

    return BufferedMarketResult(sol, reason, sol.retcode, t_end, triggered_fund[], boundaries)
end
