# Agent Execution Guidelines for Verity

Default execution is **local** on this machine.

1. **Edit and run here**: tests, scripts, dry-runs, and pipelines use the local Python 3.13 environment (`.venv`, `uv run`, or `make test`).
2. **Do not sync or SSH to `ai-box` unless the operator explicitly asks.** Remote compute stays deferred until the local daily path is stable (`./scripts/sync_to_ai_box.sh` remains opt-in).
3. **Read the smallest sufficient context first**: start from `MODULES.md`, `ROUTING_CONSTITUTION.md`, and the owning package `README.md`. Live layers are `verity/`, `system_runtime/`, `packages/harvester/`, `packages/orchestration/`, `packages/workbench/`, and `packages/learning_hub/`.

## Working Principles

- **Think before coding**: state assumptions explicitly; if multiple interpretations exist, present structured options instead of guessing.
- **Simplicity first**: minimum code that solves the problem; no speculative features or single-use abstractions.
- **Surgical changes**: touch only what the request requires; clean up orphans created by your own changes, and report unrelated dead code rather than deleting it silently.
- **Verify goals**: pair changes with focused tests, contract checks, or clear verification output.

## Intent Resolution

1. **Contextualize** (no prompt): inspect `Output/current/`, `git log --oneline -10`, and `MODULES.md`.
2. **Explore** (read-only): scan the owning package before asking.
3. **Propose**: present 2–3 concrete options with one marked recommended.
4. **Confirm high-impact changes**: cross-module boundaries, `protocols/`, `configs/`, or destructive cleanup.
