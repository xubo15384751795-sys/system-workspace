"""
VerityEngine — standalone Julia financial mechanism engine built directly on
ModelingToolkit.jl, Symbolics.jl, and SciML solvers.

Independent financial mechanisms (`accounting.jl`, `funding.jl`, `portfolio.jl`,
`liquidity.jl`, `market.jl`) are separated from composed financial systems
(`systems/shared_market.jl`, `systems/cash_entity.jl`). All subsystems are
native ModelingToolkit `System`s composed with native namespacing, compiled via
`mtkcompile`, and solved with SciML solvers and continuous boundary callbacks.
"""
module VerityEngine

using ModelingToolkit
using NonlinearSolve
using OrdinaryDiffEq
using SparseArrays
using Symbolics

@independent_variables t
const D = Differential(t)

export t, D
export FundSpec, MarketSpec, default_fund_specs
export build_accounting
export build_funding, build_funding_surcharged
export build_portfolio, build_cash_portfolio
export build_cash_buffer_liquidity
export build_market, build_fund
export build_shared_market
export ComposedFinancialModel, compose_financial_system
export StructuralJacobianReport, analyze_structural_jacobian
export SimulationResult, solve_financial_system
export CashFundSpec, build_cash_fund, build_cash_shared_market
export BufferedCashFundSpec, BufferedSharedMarketModel
export build_buffered_cash_fund, build_buffered_cash_shared_market, compose_buffered_cash_shared_market
export CashBoundaryStatus, CashSimulationResult, solve_cash_entity
export BufferedMarketResult, solve_buffered_cash_shared_market

# Independent financial mechanisms
include("accounting.jl")
include("funding.jl")
include("portfolio.jl")
include("liquidity.jl")
include("market.jl")

# Composed financial systems
include("systems/shared_market.jl")
include("systems/cash_entity.jl")

end # module VerityEngine
