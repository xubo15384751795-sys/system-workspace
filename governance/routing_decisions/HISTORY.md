# Routing Decisions History

Consolidated index of the 97 historical decision YAMLs previously stored under
`governance/routing_decisions/`. Full original contents are preserved in git history
(e.g. `git show 5559005:governance/routing_decisions/<file>` or tag `archive/pre-slim-2026-12-25`).

| File | Status / Decision | Summary |
|---|---|---|
| `2026-07-11-decision-loop-effective-size.yaml` |  |  |
| `2026-07-11-paper-portfolio-shadow-nav.yaml` | accepted | Phase 5 — paper portfolio shadow NAV + EXIT/stance alerts |
| `2026-07-11-stance-size-decision-refactor.yaml` | accepted | Phase 4 — trade decision power structure: stance × size |
| `2026-07-12-nonlinear-framework-prereg.yaml` | FROZEN |  |
| `2026-07-17-distributed-regulation-probe.yaml` | active_probe |  |
| `2026-07-18-deformation-v1-estate-settlement.yaml` | FROZEN |  |
| `2026-07-18-e3-three-replication-protocol.yaml` | FROZEN |  |
| `2026-07-18-flagship-stock-hypothesis-prereg.yaml` | FROZEN |  |
| `2026-07-18-governance-attention-shape-migration.yaml` | ACCEPTED |  |
| `2026-07-18-t4-noncommutativity-protocol.yaml` | FROZEN |  |
| `2026-07-19-phase-4-paths-canonicalization.yaml` | ACCEPTED |  |
| `2026-07-25-ci-gate-closure.yaml` | ACCEPTED |  |
| `2026-07-27-ci-enforcement-private-repo.yaml` | ACCEPTED |  |
| `2026-07-27-p0-2-compress-wave5.yaml` | ACCEPTED |  |
| `2026-07-27-p0-2-refresh-bundle-wave3.yaml` | ACCEPTED |  |
| `2026-07-27-p0-2-split-wave4.yaml` | ACCEPTED |  |
| `2026-07-27-p0-2-sys-output-sandbox.yaml` | ACCEPTED |  |
| `2026-07-27-p0-3-callable-e2e-wave1.yaml` | ACCEPTED |  |
| `2026-07-27-p0-3-callable-e2e-wave2.yaml` | ACCEPTED |  |
| `2026-07-27-p0-4-freshness-ttl-schedule.yaml` | ACCEPTED |  |
| `2026-07-27-p0-4-monitoring-classification.yaml` | ACCEPTED |  |
| `2026-07-27-runtime-status-contract.yaml` | ACCEPTED |  |
| `2026-07-30-roadmap-progress-state-machine.yaml` | ACCEPTED |  |
| `2026-07-31-daily-run-recurring-failures.yaml` | ACCEPTED |  |
| `2026-07-31-governance-closure.yaml` | ACCEPTED |  |
| `2026-07-31-local-ci-guardrails.yaml` | ACCEPTED |  |
| `2026-08-01-data-retention-visibility.yaml` | ACCEPTED |  |
| `2026-08-01-dependency-lock-closure.yaml` | ACCEPTED |  |
| `2026-08-01-etf-refresh-artifact-honesty.yaml` | ACCEPTED |  |
| `2026-08-01-proxy-quality-gate-coverage.yaml` | ACCEPTED |  |
| `2026-08-03-monitoring-coverage-debt-baseline.yaml` | ACCEPTED |  |
| `2026-08-09-dagster-launchd-dvc-hardening.yaml` | adopted | Harden high-ROI cutover: launchd default path executes Dagster daily_job via orchestration.cli; lega |
| `2026-08-09-high-roi-mature-module-replace.yaml` | adopted | In-place cutover of daily/refresh orchestration to Dagster; Pandera+GE for content-clock quality; DV |
| `2026-08-10-daily-partial-failure-repair.yaml` | adopted | Repair overnight partial_failure: reorder system_index/work_brief/readme_first before freshness_vali |
| `2026-08-10-dvc-ge-hardening.yaml` | adopted | Harden DVC promote for no-scm local remotes (seed configs/dvc/config with no_scm, relative remote UR |
| `2026-08-10-nlp-learning-hub-hardening.yaml` | adopted | Fix workbench/framework nlp package collision by renaming framework translator to framework_nlp; res |
| `2026-08-10-observability-openbb-cutover.yaml` | adopted | Wire optional Sentry + Datadog event sinks into operator notify paths (daily/refresh failure and fre |
| `2026-08-10-refresh-freshness-weekly-advisory.yaml` | adopted | Bootstrap orchestration on sys.path for ./sys refresh; treat temporal ordering rules that involve we |
| `2026-08-12-system-optimization-e0-ws1-ws2a.yaml` | adopted | Execute the first dependency-ordered slice of the comprehensive system optimization plan: establish  |
| `2026-08-12-system-optimization-ws10-safe-monitoring.yaml` | adopted | Execute the safe WS10 contract slice from the comprehensive system optimization plan: reconcile prod |
| `2026-08-12-system-stabilization.yaml` | adopted | Freeze baseline at 27117d5 for system stabilization. Establish hermetic test classification so defau |
| `2026-08-17-python-313-unification.yaml` | adopted | Select Python 3.13 as the only supported runtime for the active System workspace. The prior >=3.12,< |
| `2026-08-19-data-reliability-convergence.yaml` | adopted | Close the data-reliability gap at the Source -> ProviderAttempt -> Observation -> Availability -> Me |
| `2026-08-19-noop-completed-operational-state.yaml` | adopted | Tighten RunOutcome.operational_state so FRESH_READY requires authoritative mode AND COMMITTED publis |
| `2026-08-19-verity-product-identity.yaml` | superseded | Adopt Verity as the product identity and rewrite the root README as a homepage for the evidence-gove |
| `2026-08-22-cross-asset-data-repair.yaml` | adopted | Repair the cross-asset ETF workspace mirror and the CFTC leveraged-money cache after detecting dupli |
| `2026-08-22-data-contract-observation-and-runtime-events.yaml` | adopted | Put the new cross-asset structural contract behind an explicit shadow/enforce switch, preserve its f |
| `2026-08-22-dvc-icloud-temporary-backup.yaml` | ACCEPTED |  |
| `2026-08-22-external-source-repair.yaml` | active | Repair external indicator endpoints without lowering semantic gates |
| `2026-08-22-observability-feishu-deadman-launchd.yaml` | active | Sentry and Telegram run observability with an independent daily-run dead-man switch |
| `2026-08-22-output-runs-retention.yaml` | ACCEPTED |  |
| `2026-08-23-config-clock-hygiene.yaml` | adopted | Consolidate active workspace configuration under configs/, retire the stale root Config inventory as |
| `2026-08-23-dagster-default-path-order-and-pointer-debug.yaml` | adopted | Repair two deterministic default-path defects found by an end-to-end debug: generation publication w |
| `2026-08-23-data-reliability-window-reset.yaml` | active | Reset the data-reliability evidence window on the Stage 0–4 baseline |
| `2026-08-23-stage0-5-operational-completion.yaml` | active | Close the actionable Stage 0-5 recovery and operating-foundation items |
| `2026-08-23-verity-root-distribution-rename.yaml` | adopted | Complete the Verity identity migration for the root Python distribution. Rename only the root distri |
| `2026-08-23-wave1-pandera-duckdb-compatibility.yaml` | adopted | Begin the Pandera and DuckDB migration as compatibility seams without changing the production launch |
| `2026-08-24-ci-boundary-evidence-repair.yaml` | ACCEPTED |  |
| `2026-08-24-ci-lint-pyyaml.yaml` | adopted | Close CI lint, wheel-build, and clean-checkout failures without adding a second dependency installer |
| `2026-08-24-cross-asset-volume-pollution-repair.yaml` | adopted | Correct a release-boundary adapter defect that dropped ETF OHLCV fields from registry long-form rows |
| `2026-08-24-experiment-protocol-v1.yaml` | adopted | Establish an engine-neutral Experiment Protocol as the governed boundary for Qlib and future NLP, ti |
| `2026-08-24-experiment-tracking-local-contract.yaml` | adopted | Add an MLflow-level, filesystem-backed experiment record to every RunBundle without installing a sec |
| `2026-08-24-freeze-attention-admission.yaml` | adopted | Align freeze admission with the attention-shape model. Root file count is inventory, not a gate. Has |
| `2026-08-24-provider-release-calendar-shadow.yaml` | adopted | Add a declarative provider publication-calendar shadow clock to the existing causal availability eva |
| `2026-08-24-replacement-map-slice-0-1.yaml` | adopted | Start the replacement-map landing as a shadow observation counter, Pandera diagnostic alignment, and |
| `2026-08-24-replacement-map-wave1-retire-great-expectations.yaml` | adopted | Retire great_expectations from the workspace. The package was never invoked: ge_suite guarded its im |
| `2026-08-24-replacement-map-wave2-duckdb-default.yaml` | adopted | Make the canonical DuckDB writer (PRIMARY KEY(symbol,date), CHECK(close>0)) the default cross-asset  |
| `2026-08-24-replacement-map-wave3-dlt-shadow-pilot.yaml` | adopted | Pilot dlt as a shadow ingestion path for the CFTC TFF Leveraged-Funds E-mini S&P 500 indicator witho |
| `2026-08-24-replacement-map-wave4-block-checks.yaml` | adopted | Compile one non-core block_* registry leaf into a blocking Dagster check that records blocked_upstre |
| `2026-08-24-replacement-map-wave4-degrade-policy.yaml` | adopted | Compile one hold_flat registry leaf into a degrade-and-continue Dagster graph so a failed source can |
| `2026-08-24-replacement-map-wave4-quality-checks.yaml` | adopted | Compile quality evaluations into non-blocking Dagster asset checks without changing daily_job, launc |
| `2026-08-24-replacement-map-wave4-shadow-asset.yaml` | adopted | Compile one continue_with_warning registry leaf into a shadow Dagster asset without changing daily_j |
| `2026-08-24-scripts-pipeline-ownership.yaml` | adopted | Close the scripts integration-layer ownership gap without changing the default execution authority o |
| `2026-08-25-replacement-map-cross-wave-pit.yaml` | adopted | Close the local fixture gap for vintage and point-in-time selection without claiming that DuckDB or  |
| `2026-08-25-replacement-map-operator-absorption.yaml` | adopted | Absorb the twelve replacement-map shadow and evidence operators from the root scripts surface into t |
| `2026-08-25-replacement-map-wave1-4-batch.yaml` | adopted | Land the next reversible replacement-map batch: align the Pandera diagnostic with the existing non-e |
| `2026-08-25-replacement-map-wave2-duckdb-dvc.yaml` | adopted | Make DuckDB the canonical cross-asset panel write path, retain Parquet as a compatibility export, an |
| `2026-08-25-replacement-map-wave3-dlt-window.yaml` | adopted | Add a fail-closed observation-window gate for the dlt provider migration. Cache-only shadow reports  |
| `2026-08-25-replacement-map-wave3-series-shadow.yaml` | adopted | Extend the dlt pilot from one CFTC fixture to a reusable cache-only source for normalized external i |
| `2026-08-25-replacement-map-wave4-core-boundary-01.yaml` | adopted | Add a separate, stopped Dagster-native shadow pilot for the two first core current writers: neutral_ |
| `2026-08-25-replacement-map-wave4-dual-run-comparator.yaml` | adopted | Add the read-only evidence comparator required before a native daily graph can be promoted. It consu |
| `2026-08-25-replacement-map-wave4-dual-track-operator.yaml` | adopted | Add an explicit operator for the first real native/current observation pair. The operator requires s |
| `2026-08-25-replacement-map-wave4-dual-track-window.yaml` | adopted | Add a read-only window gate over the isolated legacy/native dual-track reports. The gate requires re |
| `2026-08-25-replacement-map-wave4-file-boundary-01.yaml` | adopted | Migrate the first shared Output/current writer, build_data_gaps, behind an explicit materialization- |
| `2026-08-25-replacement-map-wave4-file-boundary-02.yaml` | adopted | Extend the reversible native file-boundary pilot from build_data_gaps to the next three non-core cur |
| `2026-08-25-replacement-map-wave4-file-boundary-03.yaml` | adopted | Extend the reversible native file-boundary shadow from the first four non-core current writers to th |
| `2026-08-25-replacement-map-wave4-file-boundary-04.yaml` | adopted | Extend the reversible native file-boundary shadow to the remaining non-core current-surface readout  |
| `2026-08-25-replacement-map-wave4-file-boundary-parity.yaml` | adopted | Add a read-only operator parity gate for the eleven registry-tagged generation-local current-surface |
| `2026-08-25-replacement-map-wave4-native-batch-02.yaml` | adopted | Compile a second reversible Dagster-native asset batch from explicit registry tags. Add build_artifa |
| `2026-08-25-replacement-map-wave4-native-batch-03.yaml` | adopted | Add two read-only, non-core report builders to the reversible Dagster-native pilot: evidence_grade_r |
| `2026-08-25-replacement-map-wave4-native-daily-assets-01.yaml` | adopted | Add the first full-plan Dagster native asset graph as an explicit opt-in execution seam. It compiles |
| `2026-08-25-replacement-map-wave4-native-full-plan-shadow.yaml` | adopted | Add a safe operator evidence gate for the complete compiled daily plan. Both Dagster orchestration p |
| `2026-08-25-replacement-map-wave4-native-parity.yaml` | adopted | Add an operator-only parity record for the registry-tagged Dagster native asset batch. It materializ |
| `2026-08-25-replacement-map-wave4-native-quality-01.yaml` | adopted | Move the existing measurement_quality_report quality pilot one seam closer to Dagster-native executi |
| `2026-09-05-deformation-v1-archive-directory-rename.yaml` | adopted | Keep Deformation v1 evidence in-repo under packages/framework_v1_archive so the tree no longer looks |
| `2026-09-26-structural-cleanup-land.yaml` | active | Land structural cleanup steps 2–6 and script relocation |
| `2026-09-cleanup-epoch.yaml` | active | Cleanup epoch covering Phase 1–3 L3 changes |
