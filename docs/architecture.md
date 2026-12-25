# Verity Architecture Reference

Unified architecture reference. For runtime authority and clock policies, see:
- `docs/architecture/authority_runtime_matrix.md`
- `docs/operations/clock_strategy.md`
- `docs/measurements/macro_pressure_mechanism_cards.md`
- `governance/repo_layout_map.md`
- `governance/architecture_reality_decisions.md`


---

## Canonical ID Contract

# Canonical ID / schema contract

## Purpose

The runtime chain is represented as four producer objects plus an explicit
decision object:

```text
Observation -> Measurement -> Evidence -> Claim -> Judgment
```

The machine-readable contract is [`protocols/canonical_chain.schema.json`](../../protocols/canonical_chain.schema.json), and the constructors/validator live in [`system_runtime/canonical_ids.py`](../../system_runtime/canonical_ids.py).

## ID rules

Each ID is a deterministic SHA-256 digest over normalized identity fields. The
digest is shortened to 128 bits and namespaced by object type:

| Object | Prefix | Identity includes | Volatile fields excluded |
| --- | --- | --- | --- |
| Observation | `obs_` | canonical series, observed/vintage time, value, scope, status, source and snapshot hash | run ID, generated time, parser logs |
| Measurement | `mea_` | sorted observation IDs, definition, method version, status and derivation | run ID, generated time |
| Evidence | `evd_` | sorted measurement IDs, role, source, release and snapshot hash | run ID, generated time |
| Claim | `clm_` | normalized proposition, subject, predicate and policy version | current evidence set, run ID |
| Judgment | `jud_` | as-of decision, claim roles, status, confidence, ceiling, policy and synthesis versions | decision time, provenance |

The claim rule is intentional: new evidence changes the claim's links and
status, not the identity of the proposition itself. A retry over the same
source snapshot therefore remains idempotent.

## State semantics

Missingness is explicit rather than collapsed into `null`:

`AVAILABLE`, `STALE`, `DELAYED`, `MISSING`, `NOT_APPLICABLE`, `SOURCE_DOWN`,
`SCHEMA_CHANGED`, `DISCONTINUED`, and `UNKNOWN`.

Measurement derivation is separate from availability:

`OBSERVED`, `ESTIMATED`, `INTERPOLATED`, `MODELED`, `PROXY_DERIVED`,
`ASSUMED`, and `NOT_OBSERVABLE`.

Claim status is deliberately non-binary:

`SUPPORTED`, `WEAKLY_SUPPORTED`, `CONFLICTED`, `STALE`, `INSUFFICIENT_DATA`,
`UNOBSERVABLE`, and `WATCH`.

Judgment is a separate policy output. It must reference at least one
canonical Claim and explicitly partition supporting, conflicting, and
research-only claims. A four-object producer chain can therefore be valid
lineage while still being `DIAGNOSTIC_ONLY`; it cannot grant publication or
promotion authority without Claim -> Judgment validation.

## Compatibility and migration boundary

This phase does not migrate orchestration. Existing output fields remain in
place, including the legacy `macro_pressure_measurement` and public `C005`
label. New consumers can read `canonical_chain` or the compact
`canonical_ids` block. The neutral pressure producer now emits a fully
validated chain, and Workbench NLP chunk evidence IDs use the canonical
`evd_` generator. New Claim Ladder state entries use canonical `clm_` IDs and
retain the old slug as `legacy_claim_id`.

The next migration phase may replace legacy fields only after every reader has
passed the parity fixture and the default scheduled path has been verified.
The current-schema CI validator also re-runs the cross-object validator whenever
an output contains `canonical_chain`; a permissive legacy envelope cannot
silently bypass the contract.

The orchestration migration now has a bounded shadow comparator in
`packages/orchestration/orchestration/shadow_parity.py`. It compares already
executed Dagster/direct result lists using deterministic step semantics and,
when present, all canonical IDs. Matching execution without canonical IDs
is reported as `EXECUTION_MATCH_CANONICAL_UNAVAILABLE`, not as a migration
pass. The report is always `shadow_only` with `promotion_allowed=false`; it does
not execute a second production path or change the scheduler's authority.

The executor now has a read-only bridge in
`packages/orchestration/orchestration/canonical_lineage.py`. After a successful
step it inspects only the step's declared JSON outputs, resolves the active
candidate surface (including generation mode), requires the output `run_id` to
match the current bundle, and runs the canonical-chain validator before adding
`canonical_chain` / `canonical_ids` to the step result. Failed steps, stale
outputs, invalid envelopes, and unstamped runs are ignored. This is the first
shadow-path lineage feed; it does not create IDs, publish, or switch readers.
The daily `RunBundle` recorder carries these fields into `steps.jsonl` as
additive provenance. `system_runtime.canonical_lineage.summarize_step_lineage`
now gives the alert, operator-event, and notification readers a shared
shadow-only dual-read context. It revalidates the chain and checks the compact
ID block before reporting `MATCH` or `PARITY_MISMATCH`; missing lineage is
reported as `UNAVAILABLE`. `PublishAdmission.decision_lineage` separately
validates the complete Claim -> Judgment chain and is the only canonical
lineage input that can support `ALLOW`. A missing or invalid Judgment therefore
remains `DIAGNOSTIC_ONLY`, never an implicit promotion or publication grant.

## Harvester producer boundary (SYS-18)

Harvester producers now emit an Observation-only sidecar for the cross-asset
ETF release at
`provenance/cross_asset_daily_panel.canonical_observations.jsonl`. Each record
uses the existing `obs_` constructor and links back to the accepted release
hash. Provider fallback metadata remains provenance-side: every ETF series may
carry a `provider_attempt_id` (`att_...`), attempt number, source tier, outcome,
and retryability in `provider_outcome.series_attempts`.

This is intentionally not a Judgment object and does not change the producer
ID rules. Measurement, Evidence, and Claim records will consume
these observations in the later producer migration; until then, the sidecar
path and count are declared in the Harvester provenance contract and validated
at release finalization.

The next additive slice now also emits
`provenance/cross_asset_daily_panel.canonical_chains.jsonl`. Each line is a
fully validated Observation -> Measurement -> Evidence -> Claim envelope for
one ETF close. The Claim is explicitly a `recorded_observation` statement with
`claim_ceiling=diagnostic_observation_only`, `promotion_allowed=false`, and
`WATCH`/`STALE` status; it is not a market or portfolio judgment. Finalization
checks the sidecar path, JSONL validity, canonical IDs, cross-object links, and
declared record count. The original Observation-only sidecar and all legacy
release fields remain unchanged.

The official long panel now uses the same bounded helper and writes matching
`official_panel.canonical_observations.jsonl` and
`official_panel.canonical_chains.jsonl` sidecars. Provider attempts and
carry-forward status remain in provenance; a missing value stays `MISSING`
instead of being coerced into a zero or a fresh observation.

Provider attempts now also carry a stable `failure_class` alongside the
legacy `reason`: `NONE`, `NO_DATA`, `PROVIDER_DOWN`, `NETWORK`,
`SCHEMA_CHANGED`, `PARSER`, `PERMISSION`, `RATE_LIMIT`, or `UNKNOWN`.
The ETF chain emits this field for every attempt, and selected observations
copy it into provenance. This keeps provider-specific wording out of
admission logic while preserving the original reason and `att_` identity. The
Harvester promotion gate reads the normalized failed-attempt classes, exposes
them in `gate_report.json`, and rejects an unrecognized class; valid classes
remain diagnostic metadata and do not silently override the existing provider
status policy.

The derived `proxy_candidate_panel` is deliberately different. It writes
`provenance/proxy_candidate_panel.measurement_spec.json`, validated by
`packages/harvester/contracts/proxy_measurement_spec.schema.json`, rather than
an Observation -> Measurement -> Evidence -> Claim sidecar. The spec records
`PROXY_DERIVED`, the input source ladder, recognized missingness states, and the
rules that prohibit imputation and carry-forward. Its ceiling is
`diagnostic_proxy_candidate_only` and `promotion_allowed=false`. A proxy can
enter the canonical research chain only after a target-specific MeasurementSpec
defines the proxy-to-target relationship, conflict/uncertainty handling, and an
explicit human-reviewed promotion gate.

## Claim Ladder producer boundary (SYS-18)

Claim Ladder state now keeps the legacy workflow fields and adds a standalone
`canonical_claim` plus `canonical_claim_id`. The claim is validated with the
same deterministic `clm_` identity rules, while `evidence_ids` remains empty
unless an evidence writer has supplied real `evd_` references. Therefore every
new ladder entry is explicitly `WATCH` with `claim_ceiling=diagnostic_watch_only`;
promotion in the workflow cannot silently become publication authority. An
invalidated ladder entry is represented as canonical `CONFLICTED` while its
legacy status remains `invalidated` for compatibility.

The Workbench C005 historical morphology report follows the same boundary. It
retains the legacy `C005` field and adds a standalone canonical claim, but keeps
`evidence_ids=[]`, `historical_evidence_only=true`, and
`promotion_allowed=false` until the underlying benchmark/residual artifacts
are promoted to first-class evidence records. A populated report therefore
does not silently become a current publishable claim.

Workbench NLP answer citations retain content-stable `evd_`-prefixed IDs for
retrieval and path-move stability, but declare `evidence_kind=RETRIEVAL_CITATION`,
`canonical_evidence=false`, and `promotion_allowed=false`. They are references
to text chunks used by the answering operator, not canonical Evidence objects:
there is no Measurement link and they cannot be consumed as current research
evidence without a separate, validated writer.

The neutral-pressure producer follows the same conservative boundary. Its
canonical Claim is bounded measurement metadata rather than a universal
research judgment: it declares `statement_kind=bounded_neutral_measurement`,
`claim_ceiling=bounded_neutral_measurement`, and `promotion_allowed=false`.
The legacy snapshot fields remain unchanged for compatibility.

## Workbench NLP event-card boundary (SYS-18)

Structural NLP event cards now carry an additive `canonical_claim_id` and
`canonical_claim` when written by the event-card exporter or promotion flow.
The claim uses the stable `clm_` identity but remains `WATCH` for candidate,
reviewed, canonical, and admitted legacy statuses; rejected and needs-revision
cards are represented as `CONFLICTED`. In all cases the claim has
`claim_ceiling=diagnostic_watch_only`, `promotion_allowed=false`, and an empty
`evidence_ids` list. A source quote is therefore traceable without being
silently promoted to canonical Evidence. The candidate ledger records the
claim ID, status, ceiling, and empty canonical evidence list for replay and
parity checks.
Rejected and needs-revision hard-case records carry the same diagnostic Claim
lineage, mapped to `CONFLICTED`, so error-mining remains traceable without
turning a negative training example into publishable evidence.

## Framework runtime evidence boundary (SYS-18)

`RuntimeEvidenceStore.build_snapshot_bundle()` now exposes an additive
`canonical_chain` through the runtime API. The bundle is a computed feature
summary, so its Measurement is `PROXY_DERIVED`, its Evidence role is `DERIVED`,
and its Claim is `diagnostic_evidence_bundle` with
`claim_ceiling=diagnostic_watch_only` and `promotion_allowed=false`. Mock input
is represented as `MISSING` and degraded input as `STALE`; neither state can be
silently promoted. Existing `families` and metadata payloads remain unchanged.

CaseLab event resolution follows the same candidate boundary. Resolver output
now carries a validated standalone Claim with empty `evidence_ids`,
`statement_kind=diagnostic_event_resolution`, and
`evidence_boundary=case_context_and_rule_output_not_canonical_evidence`.
Entity context, rule-based impact, and historical precedent remain discovery
artifacts; they cannot become current Evidence or a promoted judgment without a
separate observation and measurement writer.

The CaseLab `case_library` is an even earlier historical-reference layer. Each
`CaseProfile` is now marked `artifact_class=historical_case_profile` with
`claim_ceiling=historical_reference_only` and `promotion_allowed=false`; the
model rejects attempts to load a current-evidence or promotable case profile.
Similarity and precedent consumers can continue reading the legacy vector and
narrative fields, but a case profile must be re-measured through a fresh
Observation/Measurement writer before it can participate in a current claim.

## Acceptance criteria

1. The parity fixture validates against the JSON Schema and all four producer cross-object links.
2. Re-running a producer over unchanged input yields the same producer IDs;
   re-running the same policy for the same Claim set yields the same Judgment ID.
3. Changing an observation value changes observation and measurement IDs while keeping the proposition's claim ID stable.
4. A broken observation -> measurement -> evidence -> claim link fails validation; a broken Claim -> Judgment link fails decision admission.
5. Existing framework-output validation remains green with the optional canonical envelope present.
6. A proxy candidate without a valid measurement specification fails release finalization;
   a valid proxy spec still cannot authorize promotion.
7. Orchestration shadow comparison reports execution parity separately from
   canonical-lineage parity and never grants publish authority.
8. A current-run, validator-approved declared output can move shadow status to
   canonical-lineage `MATCH`; a prior-run or failed-step output cannot.
9. A complete current-run Claim -> Judgment lineage can support decision
   admission; a missing or mismatched Judgment remains `DIAGNOSTIC_ONLY`.
10. Alert/operator/notification readers expose the same shadow-only lineage
   context, while publish/current/admission verdicts never treat research-only
   K/X context as canonical Claim authority.


---

## Channel Role Map

# Channel Role Map

**Version:** 1.0  
**Date:** 2026-06-19  
**Status:** Active — replaces 4-channel average as primary interpretation framework

---

## Core Principle

M/D/K/X are **structural state detectors**, not directional predictors.

Each channel answers a specific question about the current market structure.
The system does NOT predict "will the market go up or down."
Instead, it identifies "what state are we in, and what actions are permitted."

---

## Channel Roles

### M — Anchor Repricing Detector

**Question it answers:** Is the macro anchor (policy/valuation) being repriced?

| Aspect | Detail |
|--------|--------|
| What it measures | Policy-valuation gap, macro momentum |
| Valid range | Typically -4 to +4 |
| When M < 0 | Macro anchor in relief/m accommodative mode |
| When M > 0 | Macro anchor under stress, repricing risk |
| Best use | Regime change detection — large M swings predict vol spikes |
| NOT for | Directional prediction (29y agreement: 48.3%) |
| Key stat | Large M swings (>1.5σ in 5d) predict 21d vol increase (p=0.011) |

**Permitted actions when M is active:**
- Flag "anchor repricing risk"
- Lower directional conviction
- Allow "RESEARCH_REVIEW" status

**Forbidden actions:**
- Generate BUY/SELL signals from M alone
- Claim M predicts market direction

---

### D — Path Compression Detector

**Question it answers:** Is the market's action space narrowing?

| Aspect | Detail |
|--------|--------|
| What it measures | Path geometry, deformation, contraction |
| Valid range | Typically -4 to +4 |
| When D < 0 | Path expanding, action space wide |
| When D > 0 | Path compressing, action space narrowing |
| Best use | Identifying when markets are "coiling" before a move |
| NOT for | Directional prediction (29y agreement: 48.2%) |
| Key stat | D>0 predicts future vol decrease (mean reversion, p<0.001) |

**Permitted actions when D is active:**
- Flag "path compression — expect eventual resolution"
- Increase monitoring frequency
- Allow "WATCH" status

**Forbidden actions:**
- Predict direction of resolution
- Use D as standalone signal

---

### K — Curvature Stress Detector

**Question it answers:** Is the structural curvature abnormal?

| Aspect | Detail |
|--------|--------|
| What it measures | Credit spread curvature, VIX term structure, tail risk |
| Valid range | Typically -4 to +4 |
| When K < 0 | Low structural stress, curvature compressed |
| When K > 0 | Elevated structural stress, curvature expanding |
| Best use | Confirmation signal, vol regime indicator |
| NOT for | Standalone directional prediction (29y agreement: 49.5%) |
| Key stat | r=+0.09 with 21d forward vol (p<0.001). Best single channel (37% of years). |
| Caveat | Works in some years (2026: 61%), fails in others (2024: 45%). Regime-dependent. |

**Permitted actions when K is active:**
- Confirm X's stress readings
- Adjust confidence level
- Allow "SMALL_SIZE_ALLOWED" when K and X agree

**Forbidden actions:**
- Use K as sole directional signal
- Assume K will work in all regimes

---

### X — Primary Stress/Volatility Detector

**Question it answers:** Is there hidden leverage accumulation or cross-market stress?

| Aspect | Detail |
|--------|--------|
| What it measures | Cross-market leverage, shadow exposure, stress propagation |
| Valid range | Typically -4 to +4 |
| When X < 0 | Low cross-market stress, leverage contained |
| When X > 0 | Elevated cross-market stress, leverage building |
| Best use | PRIMARY risk indicator. Best vol/stress detector in the system. |
| NOT for | Directional prediction (29y agreement: 45.6%) |
| Key stat | r=+0.34 with 21d forward vol (p<0.001). 88% stress event detection. 89% vol spike detection. |
| Strength | Highest signal-to-noise ratio of all channels for risk detection |

**Permitted actions when X is active:**
- Enter "STRESS_WATCH" mode
- Block directional trades
- Increase hedging
- Generate "NO_TRADE" gate

**Forbidden actions:**
- Ignore X when it flags stress
- Use X for directional alpha

---

## Interaction Rules

### When channels agree

| Scenario | Action |
|----------|--------|
| X>0 and K>0 | **STRESS_WATCH** — high confidence stress detection |
| M swings sharply + X>0 | **REGIME_CHANGE_RISK** — anchor repricing + stress |
| M<0 and K<0 and X<0 | **ALL_CLEAR** — low stress, allow directional hypothesis |
| D>0 + any other >0 | **COMPRESSION_STRESS** — narrowing + stress = watch for resolution |

### When channels disagree

| Scenario | Action |
|----------|--------|
| X>0 but K<0 | Stress in leverage, not in curvature — **WATCH** |
| K>0 but X<0 | Curvature stress, no leverage — **RESEARCH_REVIEW** |
| M>0 but K<0 and X<0 | Anchor stress only — **WATCH**, not TRADE |
| Any 2 channels split | **NO_TRADE** — insufficient consensus |

### Automatic silence rules

| Condition | Action |
|-----------|--------|
| Channel rolling 6m agreement < 48% | **MUTE** — channel has no predictive value |
| Channel data < 252 days | **MUTE** — insufficient calibration |
| Channel value at extreme (>3σ) | **FLAG** — possible data error or regime extreme |

---

## Action Gate Hierarchy

From most restrictive to least:

1. **NO_TRADE** — system says "do nothing"
2. **WATCH** — monitor, no action
3. **RESEARCH_REVIEW** — investigate, paper trade only
4. **SMALL_SIZE_ALLOWED** — tiny position, strict stops
5. **DIRECTIONAL_HYPOTHESIS_ONLY** — can express view, not execute

Default state: **RESEARCH_REVIEW**

Only channels that pass their calibration check AND agree with at least one other channel can upgrade the gate.

---

## Deprecation Notice

**`4-channel average` is deprecated as of 2026-06-19.**

29-year backtest shows 4-channel average has 45.6% directional agreement — worse than any individual channel and well below the buy-and-hold baseline (~56%).

The average was mixing directional signals (M, K) with risk signals (X, D), producing a meaningless composite.

Use this Channel Role Map instead.


---

## External Tooling Governance

# External Tooling for Test/Audit Acceleration

## 1. pytest with markers

We use pytest markers to partition the test suite into targeted groups.
This avoids running the full 700+ test suite during every promotion check.

### Marker reference

| Marker | What it guards | Approx. count |
|---|---|---|
| `critical_gate` | Routing gate, config audit, force promotion trace | ~11 |
| `semantic` | Concept registry, proxy semantics, NOT_IMPLEMENTED | ~12 |
| `data_boundary` | Boundary, freshness, provenance, Harvester adapter | ~15 |
| `benchmark` | Qlib placeholder, comparison validity | ~6 |
| `report` | Report verdict gate, export validation | ~5 |
| `governance_loop` | Ledger, escalation, incident lifecycle | ~6 |
| `slow` | Long-running tests (>10s) | ~0 (add as needed) |

### Quick commands

```bash
# Fastest — critical gates only (~10s)
pytest -n auto -m critical_gate -v

# Pre-promotion — gates + semantics + boundaries (~60s)
pytest -n auto -m "critical_gate or semantic or data_boundary or report" -v

# Full preflight (including SDRS framework tests)
cd structural_deformation_research_system
pytest -n auto -m "semantic or data_boundary or benchmark" -q

# From project root with Justfile
just smoke       # critical_gate + semantic
just promotion   # full preflight including semgrep
just nightly     # everything
```

## 2. pytest-xdist

Installed via `pip install pytest-xdist`. Use `-n auto` to parallelise
by CPU core count. On an 8-core machine this cuts ~120s suite → ~30s.

## 3. semgrep

Installed via `pip install semgrep`. We ship five custom rules:

| Rule file | What it catches |
|---|---|
| `semgrep_rules/http-acquisition.yaml` | Direct HTTP fetch in Deformation core (DATA_BOUNDARY.md) |
| `semgrep_rules/silent-except-pass.yaml` | `except Exception: pass` in promote_snapshot/gate code |
| `semgrep_rules/legacy-backend.yaml` | Hardcoded `"legacy"` default where `"harvester"` is required |
| `semgrep_rules/force-accountability.yaml` | `--force` without `--authorized-by` / `--reason` |
| `semgrep_rules/missing-report-verdict.yaml` | Report generated without `validate_report_verdict()` |

Usage:

```bash
semgrep --config=semgrep_rules/ --error
```

The `just promotion` target runs semgrep after tests.

## 4. Recommended CI flow

```
just smoke          # 30s  — fast feedback
just promotion      # 90s  — pre-promotion gate
just nightly        # 300s — full regression (scheduled or on merge)
```

## 5. Build system recommendation: skip Pants/Bazel for now

**Recommendation:** Do NOT adopt Pants, Nx, or Bazel at this stage.

| Tool | Cost to adopt | Benefit for this project |
|------|---------------|--------------------------|
| **pytest + xdist** | Zero (already using pytest) | Cuts test time 4× on 8-core machine |
| **semgrep** | `pip install` | Catches 5 governance anti-patterns |
| **just** | `brew install` | Names the 6 common test targets |
| **Pants** | 2-3 days to migrate BUILD files | Remote caching helps only if CI is the bottleneck |
| **Bazel** | 1-2 weeks + `BUILD` per directory | Overkill: no C++/Java/Rust, no monorepo, no container builds |
| **Nx** | 1 day to wire task graph | Adds graph abstraction without meaningful computation |
| **nox** | `pip install` | Reasonable alternative to Justfile, but less ergonomic |

**Why not Pants:**

- This project has no heterogeneous-language builds (pure Python).
- There is no monorepo spanning multiple build systems.
- Test isolation is already handled by pytest-xdist.
- Dependency caching is not a bottleneck: pip install is <10s.
- Pants requires `BUILD` files per directory and a non-trivial `pants.toml`.
- The project's test suite is 700 tests, not 70,000 — well within pytest's sweet spot.

**When to revisit:**

- If CI test time exceeds 10 minutes after xdist is in use.
- If you add C++/Rust extensions or a second language.
- If the test suite grows beyond 5,000 tests and remote caching becomes valuable.

### What to do instead

1. `pip install pytest-xdist semgrep`
2. `brew install just`
3. Run `just promotion` before every promotion
4. Add `just nightly` to a weekly CI schedule
5. Revisit this decision when CI test time exceeds 10 minutes

## 6. External Tool Integration — Routing Decisions

The following routing decisions govern the integration of three external tools
(OpenBB, GluonTS, Qlib) into the system. Each decision is a YAML artifact in
`Output/system_learning/routing_decisions/`.

| Decision ID | Tool | Scope | Key constraint |
|---|---|---|---|
| `2026-05-17-catalog-protocol-unification` | None (protocol) | DataHubLite + freshness dataset-mode | Consumer-side protocol fix, no producer changes |
| `2026-05-17-openbb-acquisition-consolidation` | OpenBB | Harvester provider consolidation | OpenBB only in Harvester; boundary test enforced |
| `2026-05-17-qlib-executor-promotion` | Qlib | Real Qlib binary dump + anti-gaming | Qlib stays file-isolated sandbox; anti-gaming guards placeholder metrics |
| `2026-05-17-gluonts-probabilistic-forecasting` | GluonTS | Probabilistic regime + anomaly | Add-alongside, not replace; regime path uses runnable SeasonalNaive baseline |

All decisions pass through: routing_gate → decision_trace → semantic_registry → module_authority.


---

## Funding Path Stress Operator

# Operator: `FUNDING_PATH_STRESS`

Family: `compression` (pre-realization)
Status: **prototype** — spec + detector are in place; realized-case calibration is
still light (see §5). Not yet allowed to affect core judgment authority; runs as
a research-only overlay under `allowed_to_affect_core_judgment: false`.

This spec follows the 6-part operator template proposed in the capability-upgrade
plan: `inputs`, `trigger`, `persistence`, `invalidation`, `historical case`,
`position translation`. Everything in this doc is *what the operator claims to
observe*, not a promise about trade P/L.

---

## 1. Inputs (proxies)

Purpose: catch stress on the funding rail before it prints in HY / equity vol.
Everything here must be in `Data/harvester/exports/latest/data/benchmark_panel.parquet`.

| role                         | series (panel `series_id`)             | notes |
|------------------------------|----------------------------------------|-------|
| overnight funding vs. floor  | `DERIVED:SOFR_IORB_SPREAD`             | primary. positive spread = funding trading rich vs. floor. |
| RRP drain                    | `FRED:RRPONTSYD`                       | fast declines = cash leaves RRP; combined with reserve moves flags balance-sheet stress. |
| reserve balances             | `FRED:WRESBAL`                         | weekly. contraction = plumbing tightening. |
| TGA                          | `FRED:WTREGEN`                         | weekly. rapid build = reserves drained even without policy action. |
| CP–Tbill spread              | `DERIVED:CP_TBILL_SPREAD`              | corporate funding stress echo. |
| Fed liquidity backstops      | `H41:btfp`, `H41:discount_window`      | if these move, part of the operator becomes non-invertible (see §4). |
| confirmation — rates vol     | `CBOE:MOVE`                            | not a trigger. only used to reject noise. |

Failure modes of these proxies (must be recorded in `panel.quality_flag` or in
`KNOWN_DATA_GAPS`):

- `DERIVED:SOFR_IORB_SPREAD` starts 2021-07 → operator cannot be evaluated on
  2019-09 with SOFR alone; historical replay must fall back to
  `DERIVED:CP_TBILL_SPREAD` + reserve/TGA path (see §5).
- Reserve balances / TGA are weekly (Wednesdays) → daily activation must not
  demand fresh values every day; interpolate as "held" with a `stale=True`
  marker rather than forward-projected.

## 2. Trigger

An activation candidate is emitted for date *t* when **all** of the following
hold on the same window:

1. `z_5d(SOFR_IORB_SPREAD) ≥ +1.5σ` **or** absolute spread ≥ +5bp for at least
   3 of the last 5 business days. *(pre-2021 windows: substitute
   `z_20d(CP_TBILL_SPREAD) ≥ +1.5σ`.)*
2. Balance-sheet path: `ΔWRESBAL_4w < 0` **or** `ΔWTREGEN_4w > 0` at a rate in
   the top decile of the trailing 5-year window. This is the "path" part — the
   operator does not fire on a single-day spike alone.
3. `MOVE` is not simultaneously collapsing (`z_20d(MOVE) > −1σ`). If MOVE is
   deeply negative, we suspect data-alignment or a benign carry episode rather
   than funding stress.

Trigger score (`activation ∈ [0, 1]`):
```
activation = clip(
    0.5 * softclip(z_5d(SOFR_IORB_SPREAD), 3σ)
  + 0.3 * softclip(-ΔWRESBAL_4w_pctile, 1.0)
  + 0.2 * softclip( ΔWTREGEN_4w_pctile, 1.0),
    0.0, 1.0,
)
```
Threshold for "candidate emitted": `activation ≥ 0.55`. Threshold for "operator
counts against risk-budget": `activation ≥ 0.70` **and** persistence gate in §3
passes.

## 3. Persistence

A single-day trigger is treated as noise. The operator only enters the run
bundle when:

- `activation ≥ 0.55` on at least 3 of the last 5 business days, **and**
- the 5-day mean of `SOFR_IORB_SPREAD` (or CP–Tbill fallback) is above its
  60-day median.

Persistence produces an `entered_at` timestamp. The operator stays "on" until
one of the invalidation conditions in §4 fires; it does **not** decay
automatically.

## 4. Invalidation

The operator turns off (and is recorded as `invalidated`, not `resolved`) when
any of these hold:

- `H41:discount_window` or `H41:btfp` prints a > 20% week-over-week jump, or a
  new named facility appears in the H.4.1 release. This is the "policy erases
  the funding path" case — the operator's compression assumption no longer
  applies because a `LIQUIDITY_FACILITY` intervention is composed on top.
  The activation is *not* rewritten historically; we record
  `superseded_by = LIQUIDITY_FACILITY`.
- `SOFR_IORB_SPREAD` back below +2bp for 5 consecutive days **and** reserve
  balances no longer contracting on a 4-week window.
- Data-quality invalidation: if any of the top-3 inputs is `stale > 10
  business days` or `quality_flag ∈ {revoked, backfilled}`, the activation is
  downgraded to `WATCH_ONLY` and cannot promote through the gate.

Explicit non-invalidation:
- Equity drawdown, HY OAS widening, or VIX spike do **not** by themselves
  invalidate the operator. They may co-occur; they are *separate* evidence
  for other operators (`FORCED_SELLING`, `VOL_SURFACE_KINK`).

## 5. Historical case (calibration anchors)

The operator has to explain at least these windows without hand-tuning per
window:

| window            | expected activation | notes |
|-------------------|---------------------|-------|
| 2019-09-13 → 10-10 | ≥ 0.85 on ≥ 10 of 20 days | repo spike. SOFR–IORB unavailable — use CP–Tbill fallback and RRP/reserve path. |
| 2020-03-09 → 03-27 | ≥ 0.70 early, invalidated after 2020-03-17 | invalidation via `LIQUIDITY_FACILITY` (PDCF/CPFF/MMLF). We want the operator to fire *before* invalidation, not after. |
| 2023-03-08 → 03-15 | ≥ 0.65 for at least 3 days | SVB week. mostly a `DEPOSIT_RUN`, but the funding-path leg should still light up on TGA/reserve motion. |
| 2023-10-19 → 11-01 | ≤ 0.40 throughout      | rates-selloff false-positive window. If the operator fires here, the trigger is over-fit to MOVE. |

Anything else is exploratory. New windows can be added to `caselab_context/`
once we have a written before/after diagnosis.

## 6. Position translation

The operator does **not** emit trade signals. It translates into a risk-side
constraint that overlays whatever base strategy is running:

| activation state              | overlay action                                 |
|-------------------------------|------------------------------------------------|
| `< 0.55`                      | no action                                      |
| `0.55 ≤ · < 0.70` (WATCH)     | freeze new adds in leveraged / carry sleeves; do not size up equity beta |
| `≥ 0.70` and persistence pass | reduce leveraged carry exposure by ≥ 25%; require dual-confirmation (credit or rates vol) before any new long-risk add |
| `invalidated` via facility    | operator turns off, but a `POLICY_BACKSTOP_ACTIVE` flag stays on for 10 business days — do not treat the calm as clean risk-on |
| `invalidated` via data-quality| downgrade to `RESEARCH_REVIEW`; no overlay effect |

The overlay is expressed as a change to the risk-budget register, not as
trades. If a base strategy is not running, the overlay's only observable
output is the `activation`, `state`, `entered_at`, `superseded_by` fields in
the operator record.

---

## Wiring

- Registry entry: `packages/framework_v1_archive/src/operators/operator_registry.py`,
  operator name `FUNDING_PATH_STRESS`, family `compression`.
- Detector: `packages/framework_v1_archive/src/operators/mechanism/funding_path_stress.py`.
- Panel column contract: see §1 table. The detector must fail loudly if any of
  the top-3 series is missing from the panel.
- Governance: initial rollout is `allowed_to_affect_core_judgment: false`. To
  promote, we need at least 10 evaluated activation windows with human labels
  in `Data/feedback_samples/`.


---

## System Model (VSM & Wardley)

# Viable System Model — one-page health check

```mermaid
flowchart TB
  S5["S5 Identity<br/>system constitution and ownership"]
  S4["S4 Intelligence and future<br/>Paper, CaseLab, research, capability board, hypotheses inbox"]
  S3["S3 Operations control<br/>daily pipeline, registry, admission and publication gates"]
  S2["S2 Coordination<br/>protocols, schemas, version coexistence, event envelopes"]
  S1["S1 Operating units<br/>Harvester | Framework | Workbench | Learning Hub"]
  E["Environment<br/>providers, markets, users, evidence time"]
  S5 --> S4
  S5 --> S3
  S4 <--> S3
  S3 --> S2
  S2 <--> S1
  S1 <--> E
  S1 -. "exceptions only" .-> S3
```

The May failure mode was an oversized S3: more central checks and registries
reduced S1's ability to regulate itself. The target state is distributed
regulation: each S1 unit owns its assertions and tests; S2 owns only the shared
shape; S3 admits, blocks and aggregates exception heartbeats; S4 runs reversible
probes; S5 changes rarely.

Before a governance change, answer four questions:

1. Which system is being fed: S1, S2, S3, S4 or S5?
2. Is S3 absorbing logic that belongs to an S1 owner?
3. Does normal operation stay silent while deviations remain traceable?
4. Can the affected S1 unit detect the injected failure without a global path oracle?

Do not approve an S3 addition unless it removes at least as much central logic,
or it is a true cross-module admission/publication boundary.


---

## Wardley Map

# Wardley map — build only where evolution has not already won

```mermaid
flowchart LR
  Genesis["Genesis<br/>judgment machine<br/>agent constitution<br/>judgment ledger<br/>X stock model"]
  Custom["Custom<br/>thin pipeline glue<br/>measurement adapters<br/>bridge and admission wiring"]
  Product["Product<br/>DuckDB<br/>statsmodels<br/>hmmlearn<br/>package runtimes"]
  Commodity["Commodity<br/>public stress indices<br/>FRED<br/>momentum and volatility targets<br/>backtest engines"]
  Genesis --> Custom --> Product --> Commodity
```

Evolution runs left to right. Investment runs left: concentrate design effort
on judgment, constitutional boundaries, ledgers and genuinely new state models.
Keep adapters thin. Use products as libraries. Consume commodities through
replaceable providers; never rebuild them.

The build rule is one sentence: before deciding to build X, place X on this
map; if it is in Product or Commodity, do not build it. Record the placement in
the routing decision for any non-trivial build.

Redraw quarterly. A component moving right is a deletion or replacement signal,
not a reason to defend sunk cost. Measurement is presumed to drift right unless
evidence shows that its semantics remain system-specific.
