# Verity Operations Reference

Unified operational reference for entrypoints, monitoring, branch policy, limitations, and commitments.


---

## Workspace Entrypoints

# Workspace entrypoints

Operator loop for Verity lives in the root README:

```bash
./sys check
./sys open
./sys next
./sys roadmap
```

This page lists additional maintainer commands. None of them grant
publication authority.

## Status and navigation

```bash
python3 scripts/system_status.py        # one-screen workspace digest
python3 scripts/list_latest.py          # resolved latest paths per subsystem
python3 scripts/build_system_index.py   # regenerate Data/system_index/
./sys current                           # user-facing run cockpit
./sys evidence                          # benchmark + evidence dashboard
./sys artifacts                         # report artifact navigator
```

Always resolve `latest` through `find -L` or `realpath`. Treating a symlink as
an empty directory is a recorded boundary violation.

## Promotion and publication

```bash
python3 scripts/promote_snapshot.py --run <run_id>
```

`promote_snapshot.py` canonicalises a framework snapshot into
`Data/deformation/snapshots/`. It is **not** the Current-pointer authority.

Current publication is owned by `system_runtime.publish_admission` and
`system_runtime.publish_transaction`. Only an admitted, committed generation
may change `Output/current`.

## Install and aliases

```bash
uv sync --locked --all-packages
./scripts/bootstrap.sh
```

Bootstrap recreates compatibility aliases. It does not fetch git submodules.
There is no `.gitmodules` file. Layout authority:
[`governance/repo_layout_map.md`](../../governance/repo_layout_map.md).


---

## Scheduled Batch Monitor

# Scheduled Batch Monitor

**Date:** 2026-06-03
**Status:** ACTIVE

---

## What It Does

Runs the full Structural Replay pipeline daily, logs runtime events, and generates alerts when something is wrong.

```
Harvester → Structural Replay → Bridge → Warnings → Runtime Event → Alert
```

## Usage

```bash
# Full run (harvester + replay + bridge + warnings)
python3 scripts/daily_run.py

# Skip harvester (use existing data)
python3 scripts/daily_run.py --skip-harvester

# Dry run (print plan, don't execute)
python3 scripts/daily_run.py --dry-run
```

## Output

| File | Content |
|------|---------|
| `<<KEEP_STATE_{name}>>_events/YYYY-MM-DD.jsonl` | Daily runtime event log |
| `Output/state/alerts/latest_alert.json` | Machine-readable alert |
| `Output/state/alerts/latest_alert.md` | Human-readable alert |

## Runtime Event Schema

```json
{
  "run_id": "daily_20260603_0556",
  "started_at": "2026-06-03T05:56:35Z",
  "finished_at": "2026-06-03T05:56:36Z",
  "duration_s": 1.3,
  "status": "success",
  "steps": [...],
  "warnings": ["QUALITY: FULL_PROXY_REDUCED"],
  "data_freshness": {"status": "fresh", "stale_hours": 0.0}
}
```

## Warning Conditions

| Condition | Severity |
|-----------|----------|
| framework_output > 24h old | MEDIUM |
| framework_output missing | HIGH |
| coverage_status != ACTIVE_FULL | HIGH |
| quality_status contains PROXY_REDUCED | MEDIUM |
| Harvester release > 2 days old | MEDIUM |
| Harvester missing | HIGH |
| Any step failed | HIGH |

## Automation with cron

```bash
# Daily at 08:30
30 8 * * * cd /Users/a1/Verity && python3 scripts/daily_run.py >> /tmp/daily_run.log 2>&1
```

## Automation with macOS launchd

```xml
<!-- ~/Library/LaunchAgents/com.system.daily-run.plist -->
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.system.daily-run</string>
    <key>ProgramArguments</key>
    <array>
        <string>/usr/local/bin/python3</string>
        <string>/Users/a1/Verity/scripts/daily_run.py</string>
    </array>
    <key>StartCalendarInterval</key>
    <dict>
        <key>Hour</key>
        <integer>8</integer>
        <key>Minute</key>
        <integer>30</integer>
    </dict>
    <key>WorkingDirectory</key>
    <string>/Users/a1/Verity</string>
    <key>StandardOutPath</key>
    <string>/tmp/daily_run.log</string>
    <key>StandardErrorPath</key>
    <string>/tmp/daily_run.log</string>
</dict>
</plist>
```

Load with:
```bash
launchctl load ~/Library/LaunchAgents/com.system.daily-run.plist
```

## What This Solves

| Before | After |
|--------|-------|
| Manual `./sys refresh` | Automated daily run |
| No runtime events | `<<KEEP_STATE_{name}>>_events/YYYY-MM-DD.jsonl` |
| No alerts | `Output/state/alerts/latest_alert.md` |
| No freshness check | Automatic stale detection |
| Learning Hub has no data | Runtime events provide first data |


---

## Branch Protection

# Branch Protection & Merge Gate (Phase C5)

## Required: configure GitHub branch protection for `main`

The CI workflow (`.github/workflows/ci.yml`) defines a single authoritative
`merge-gate` job that `needs` all other jobs. Branch protection must require
**only** `merge-gate` as a required status check - not the individual
`pre-commit` / `lint` / `workbench` / `integration` jobs (those are already
dependencies of `merge-gate`; requiring them separately allows divergence).

### Settings (GitHub repo → Settings → Branches → Branch protection rules)

- **Branch name pattern:** `main`
- **Require a pull request before merging:** ✓
  - Required approvals: ≥1
  - Dismiss stale approvals on new push: ✓
- **Require status checks to pass before merging:** ✓
  - **Required status checks:** `merge-gate` (ONLY this one)
  - Require branches to be up to date before merging: ✓
- **Require conversation resolution before merging:** ✓
- **Do not allow bypassing the above settings:** ✓ (applies to admins too)
- **Restrict who can push to matching branches:** no one (force PR-only)

### Why only `merge-gate`

`merge-gate` (`.github/workflows/ci.yml` job `merge-gate`) `needs:` the live
jobs (`pre-commit`, `lint`, `workbench`, `harvester`, `hub`, `integration`,
and the lock/type/wheel/security jobs). It does **not** need `deformation`.
Archived Deformation v1 reproduction runs on nightly / workflow_dispatch with
`ALLOW_ARCHIVED_DEFORMATION_REPRODUCTION=1` in an isolated directory.

Requiring the individual jobs separately lets them be re-run independently and
diverge from the aggregate. Requiring only `merge-gate` makes the AND-aggregate
unbypassable: every live upstream job must pass for `merge-gate` to even run, and
`merge-gate` itself re-runs `verify_merge.py --merge` (full root pytest + live
package suites + DAG compile + governance freeze + architecture audit +
daily-run dry-run + incident regression) emitting a SHA-bound manifest.

## Local enforcement: pre-push hook

```bash
./scripts/install_pre_push_hook.sh
```

Installs `.git/hooks/pre-push` which runs `./sys verify --merge` on any push
to `main`. Feature-branch pushes are unaffected. This prevents a direct
`git push origin main` from bypassing the gate before it reaches CI.

## The merge-gate command

```bash
./sys verify --merge    # run full gate, emit SHA-bound manifest
./sys verify --check    # check existing manifest validity for current SHA
```

The manifest at `Output/verification/merge_gate_manifest.json` is bound to the
commit SHA. A stale manifest (different SHA) is automatically invalid - the
gate must be re-run after every code change. No required step uses
`continue-on-error` or `|| true`.

## What was removed (Phase C4)

- `weekly-governance.yml`: governance freeze `continue-on-error: true` → binding.
- `nightly.yml`: mypy `|| true` → binding.

The merge path no longer has any advisory-only steps.


---

## Known Limitations

# Known Limitations

**Date:** 2026-06-03
**Source:** P3 Cleanup Sprint — TODO/FIXME scan

---

## Graph / Topology / TDA (Future Research)

These are planned research directions for the `core/representation/` and `core/metrics/` modules. They are NOT bugs or missing features — they are explicit future work items.

### topology_stub.py

- Prototype persistent homology summaries over structural state windows
- Evaluate giotto-tda graph/time-series transformers against Core graph semantics

### graph_repr.py

- Map operator traces and temporal transitions into multi-layer structural graphs
- Add path-aware centrality once the graph layer has stable semantics
- Support rolling graph snapshots for dynamic fragmentation and flow analysis

### graph_features.py

- Add temporal edge semantics before interpreting edge absence as true fragmentation
- Replace bottleneck proxy with path-sensitive flow constraints when graph semantics mature
- Learn redundancy groups from adjudication history rather than fixed tags

### persistence.py

- Extend persistence evidence to rolling topology summaries when TDA is activated
- Add persistence-of-graph-state once temporal graph builders are stable

---

## Status

All 11 TODOs are in the graph/topology/TDA research area. These modules are:
- **Not in active core path** — no replay, no SigmaVector, no framework_output depends on them
- **Not paper modules** — they have real code (ellipsized stubs), just not yet implemented
- **Research directions** — intended for future structural analysis enhancements

**No action needed now.** These will be addressed when the graph/TDA research thread is activated.


---

## Commitments

# Governance as commitments

Governance is enforceable only when a named producer makes a testable promise
to a named consumer. Rules that cannot be rewritten in this form have no owner;
they enter the sunset queue rather than becoming another universal obligation.

| Producer | Promise | Consumer | Verification |
|---|---|---|---|
| Harvester | Releases are immutable and carry provenance, checksums and freshness state. | Framework, Workbench | Harvester package tests and release validation |
| Framework | Every diagnosis declares its evidence links, validity domain and uncertainty; it never fetches providers. | Workbench | Framework contract tests |
| Workbench | Current readout is published only from admitted, same-run artifacts and exposes blockers. | User, operators | current-bridge and publication tests |
| Learning Hub | Ledgers are append-only/derived, credit only changes review priority, and normal monitoring is silent. | All modules | Hub lifecycle and governance tests |
| Protocols | Schema versions coexist across migrations and do not encode one module's private implementation. | Producers and consumers | producer-consumer contract tests |
| Governance runtime | A failed admission blocks descendants and creates zero authoritative side effects. | S1 modules, user | incident-injection acceptance tests |
| Daily pipeline (`daily_pipeline_registry.yaml`) | Each step names an owner, inputs, outputs and failure behavior; the executor enforces the declared dependency result. | Downstream steps | registry/sequence and failure-propagation tests |
| Authority graph (`authority_graph_policy.yaml`) | Runtime topology cannot create a path from research/sandbox to core without an authorized bridge. | Judgment and publication gates | authority graph invariant test |
| Freshness (`configs/freshness_policy.yaml`) | Each owning producer supplies a content clock; consumers reject stale evidence before use. | Framework, Workbench, judgment | module freshness and hard-fail tests |
| Output routing (`output_routing_policy.yaml`) | Only run-local, lineage-valid candidates may replace current; rejected runs keep authoritative state unchanged. | Workbench and user | routing and current-chain tests |
| Incentive (`incentive_policy.yaml`) | Learning Hub credit can prioritize review but never grant authority. | Review queue | incentive anti-gaming tests |
| Experimental submissions (`experimental_submission_registry.yaml`) | Submitters declare expiry and rollback; the registry cannot promote to canonical. | Reviewers | supervisor exception tests |
| Proxy quality (`proxy_quality_rules.yaml`) | Proxy owners declare coverage, missingness and validity-domain deviations without changing judgment. | Operators | owner package quality tests |
| ML validation (`ml_validation_policy.yaml`) | ML owners disclose split, leakage and holdout evidence; outputs remain calibration-only until gated. | Capability board | ML integrity tests |
| Data retention (`data_retention_policy.yaml`) | Artifact owners declare retention and live dependencies before archival; active bridge inputs are preserved. | Runtime and auditors | retention dry-run checks |
| Capability registry (`capability_registry.yaml`) | Every capability states a real owner, maturity and allowed claims; registration alone proves no runtime effect. | Router and user | capability reality audit |
| Entrypoint registry (`entrypoint_registry.yaml`) | Command owners keep executable paths live and classify compatibility shims explicitly. | Operators and CI | entrypoint existence tests |
| Feedback sampling (`feedback_sampling_policy.yaml`) | Learning Hub deduplicates observations and separates accepted evidence from golden calibration samples. | Calibration consumers | sample-factory tests |
| Claim ladder (`claim_ladder_policy.yaml`) | Claim producers stay below their evidence ceiling; shadow language never becomes live permission. | Workbench and user | claim-ladder tests |
| Mechanism calibration (`mechanism_calibration_gate.yaml`) | Research owners preregister common-sample incremental evidence; promotion eligibility remains review evidence only. | Capability board | calibration-gate tests |

Sunset candidates are rules with no producer, no consumer, no observable
verification, or no consequence for violation. Initial candidates are generic
“all modules must” prose with no named writer, duplicated path lists already
owned by `system_constitution.yaml`, success-reporting requirements, and any
registry status that no executor consumes. Their destination is the existing
deferred-work/governance-thinning process; this page does not grant a new
authority or create a second registry.
