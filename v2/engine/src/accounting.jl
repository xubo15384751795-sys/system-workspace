# Accounting mechanism: purely algebraic balance-sheet identities and feasible-domain leverage.

"""
    build_accounting(; name) -> System

Independent, purely algebraic balance-sheet subsystem:

    V = P * N                  # securities valuation (identity)
    A = V + X                  # total assets: securities + cash (identity)
    E = A - B                  # equity / net worth (identity)
    L = A / E   for E > 0      # leverage ratio on solvency domain; NaN if E <= 0

All quantities here are algebraic; `P`, `N`, `B`, and `X` are bound by the
parent system (either exogenous/constants or dynamic states owned elsewhere),
so no state variables are duplicated.
"""
function build_accounting(; name::Symbol)
    @variables P(t) N(t) B(t) X(t) V(t) A(t) E(t) L(t)
    eqs = [
        V ~ P * N,
        A ~ V + X,
        E ~ A - B,
        L ~ A / ifelse(E > 0.0, E, NaN),
    ]
    return System(eqs, t, [P, N, B, X, V, A, E, L], []; name = name)
end
