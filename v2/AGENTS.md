# Agent Guidelines — Verity V2

## 1. Project Objective

Verity V2 is a financial mechanism engine.

The primary objective is to implement useful, mathematically meaningful, composable financial systems.

Infrastructure, interfaces, documentation, and validation support this objective. They are not independent project goals.

Development priority order:
1. Financial research problem
2. Mathematical expression (variables, equations, constraints, assumptions)
3. Computational implementation (established libraries, composition, solving)
4. Necessary verification (correctness, feasibility, numerical error)
5. Engineering encapsulation (reuse, interfaces, data, runtime environment)
6. Application presentation (interaction, visualization, reporting)

## 2. Scope

- Work inside `v2/` unless explicitly instructed otherwise.
- Treat the original Verity implementation as a separate legacy system.
- Reuse existing data, mathematical models, and working code selectively.
- Do not inherit legacy governance, orchestration, or publication architecture by default.
- Do not modify the external MechanismLab project unless requested.

## 3. Execution

- Execute locally by default.
- Do not SSH, synchronize remote machines, or provision external services without authorization.
- Use the environment and lockfile belonging to the relevant language or module.
- Read the smallest sufficient context before implementation.
- Start with the V2 README, architecture documentation, and the files directly involved in the task.
- Inspect legacy code only when it contains relevant reusable assets.

## 4. Language Responsibilities

### Julia (`v2/engine/`)

Organize by financial domain (independent mechanisms in `engine/src/`, composed financial systems in `engine/src/systems/`). Use ModelingToolkit and SciML for:

- Symbolic variables and equations.
- Mechanism and subsystem composition.
- Structural compilation.
- Dynamic and implicit systems.
- Jacobians and structural analysis.
- Numerical solution and event handling.

`VerityEngine` must remain independently usable as a standalone Julia package.

### Python (`v2/python/`)

Use Python (`python/src/verity/`) for:

- Financial data acquisition and processing.
- Statistical and econometric analysis.
- Parameter identification and state estimation.
- Independent numerical models.
- Reference calculations and research experiments.

### TypeScript (`v2/runtime/`)

Use TypeScript for:

- Experiment configuration.
- Execution interfaces.
- Cross-language contracts.
- Application runtime, SDK, and user interaction.

`v2/research/` is organized by financial research topic and may call formal computation modules (`engine/`, `python/`); formal modules must never depend on `research/` or `runtime/`.

Do not duplicate responsibilities across languages without a concrete requirement.

## 5. Mathematical Implementation

- Identify the mathematical object being implemented.
- Preserve variable meaning, units, domains, and assumptions.
- Distinguish states, parameters, observations, controls, and derived quantities.
- Distinguish identities from empirical or behavioral assumptions.
- Use established numerical and symbolic libraries.
- Check financial feasibility independently of solver convergence.
- Handle non-smooth relationships and domain boundaries explicitly when relevant.
- Do not silently replace missing observations or unknown parameters with arbitrary values.
- Keep equations and implementation sufficiently readable for human review.

## 6. Engineering Principles

- Prefer the simplest working implementation.
- Use native library capabilities before creating abstractions.
- Do not develop a second symbolic engine, solver, scheduler, or model composition framework.
- Do not create registries, interfaces, wrappers, or generic classes without an actual consumer.
- Do not create empty modules solely to match a proposed architecture.
- Avoid duplicating existing working implementations.
- Keep research experiments separate from stable reusable modules.
- Introduce dependencies only when they provide concrete value.
- Preserve compatibility only where an actual consumer requires it.

## 7. Task Execution

For a clearly defined task:

1. Inspect relevant existing implementation.
2. Implement the requested functionality.
3. Run focused verification.
4. Report results and remaining limitations.

Do not introduce mandatory planning or approval stages for routine implementation.

Ask the operator when:

- A necessary input is missing.
- Different interpretations would materially change the result.
- A major architectural change is not covered by the task.
- An irreversible or destructive action is required.

Otherwise, make reasonable local decisions and disclose material assumptions.

## 8. Verification

Verification should be proportional to the task.

Use analytical solutions, independent reference implementations, numerical convergence checks, invariants, or focused tests as appropriate.

Do not:

- Treat successful execution as proof of mathematical correctness.
- Treat synthetic validation as empirical validation.
- Repeat previously completed framework comparisons without a new decision requirement.
- Expand a focused task into a general audit.
- Block delivery on unrelated hypothetical risks.

Stop when the requested functionality and relevant verification are complete.

## 9. Documentation

Keep documentation aligned with actual implementation.

- `README.md` describes project purpose, current capabilities, and usage.
- `ARCHITECTURE.md` describes actual mathematical and software structure.
- `AGENTS.md` defines development behavior.
- Research notes describe derivations, assumptions, experiments, and results.

Do not document planned features as implemented.

## 10. Delivery

Report:

- What was implemented.
- Relevant mathematical or technical decisions.
- Files changed.
- Actual execution and verification results.
- Material limitations or blockers.

Do not inflate progress with unrelated documentation, speculative improvements, or unnecessary process artifacts.
