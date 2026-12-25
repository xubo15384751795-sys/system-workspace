# Current Architecture Dependency Map

- Generated at: 2026-12-25T21:48:09.135186+00:00
- Nodes: 853; internal edges: 1306
- Gate: **PASS**

## Layer inventory

| Layer | Python modules |
|---|---:|
| application | 17 |
| application_runtime | 29 |
| compatibility | 136 |
| core | 25 |
| domain | 233 |
| orchestration | 61 |
| tests | 305 |
| tools | 47 |

## Cross-layer edges

| Source | Target | Edges |
|---|---|---:|
| application | application_runtime | 19 |
| application | core | 31 |
| application | domain | 7 |
| application | orchestration | 10 |
| application_runtime | core | 18 |
| application_runtime | domain | 3 |
| application_runtime | orchestration | 9 |
| compatibility | application_runtime | 24 |
| compatibility | domain | 6 |
| domain | application_runtime | 70 |
| domain | core | 51 |
| domain | orchestration | 8 |
| orchestration | application | 2 |
| orchestration | application_runtime | 37 |
| orchestration | core | 41 |
| orchestration | domain | 21 |
| tests | application | 14 |
| tests | application_runtime | 59 |
| tests | compatibility | 30 |
| tests | core | 73 |
| tests | domain | 238 |
| tests | orchestration | 65 |
| tests | tools | 7 |
| tools | application_runtime | 25 |
| tools | core | 9 |
| tools | domain | 6 |
| tools | orchestration | 1 |

## Architecture violations

- Registered violations: 15
- Unregistered violations: 0
- All current violations have an owner: True

| Rule | Count |
|---|---:|
| ARCH-004 | 9 |
| ARCH-006 | 6 |

## Package to scripts

Production package to scripts edges: **0**

## Cycles

Detected strongly connected components: 3

| Category | Owner | Nodes |
|---|---|---:|
| error_ownership | Architecture migration | 3 |
| error_ownership | Architecture migration | 2 |
| error_ownership | Architecture migration | 2 |

## Focused ownership boundaries

| Boundary | Direct forward edges | Direct reverse edges | SCCs | Category | Owner |
|---|---:|---:|---:|---|---|
| verity ↔ orchestration | 19 | 39 | 0 | application_callback | Orchestration |
| verity ↔ workbench | 5 | 42 | 0 | shared_core_contract | System runtime |
| workbench ↔ orchestration | 7 | 20 | 0 | temporary_compatibility | Orchestration |

## Step 1 gate

| Check | Result |
|---|---|
| architecture_dag_written_to_test | True |
| all_existing_violations_have_owner | True |
| production_package_to_scripts_count | 0 |
| no_production_package_to_scripts | True |
| baseline_core_to_orchestration_domain_count | 0 |
| current_core_to_orchestration_domain_count | 0 |
| core_direction_not_increased | True |
| baseline_registered_violation_count | 22 |
| current_registered_violation_count | 15 |
| registered_debt_not_expanded | True |
| all_cycles_classified | True |
| focus_boundaries_classified | True |

This map is structural evidence. It does not promote provider, freshness, publication, or decision authority.
