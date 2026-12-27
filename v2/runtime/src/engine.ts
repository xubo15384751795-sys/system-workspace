/**
 * Thin TypeScript runtime engine that invokes the Python kernel over a
 * structured JSON CLI boundary without duplicating scientific logic.
 */

import { execFile } from "node:child_process";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { promisify } from "node:util";

import type { PipelineSummary } from "./contracts.ts";
import { buildCliArgs, type ExperimentSpec } from "./experiment.ts";

const execFileAsync = promisify(execFile);
const DEFAULT_PYTHON_DIR = resolve(dirname(fileURLToPath(import.meta.url)), "../../python");

export interface EngineOptions {
  /** Directory containing python/pyproject.toml (defaults to v2/python). */
  cwd?: string;
  /** Command used to invoke the Python CLI (default: "uv"). */
  uvBinary?: string;
  timeoutMs?: number;
}

export interface EngineRunOutcome {
  experimentId: string;
  summary: PipelineSummary;
}

export async function runExperiment(
  spec: ExperimentSpec,
  options: EngineOptions = {},
): Promise<EngineRunOutcome> {
  const uvBinary = options.uvBinary ?? "uv";
  const cliArgs = ["run", "verity", ...buildCliArgs(spec)];
  const env: NodeJS.ProcessEnv = { ...process.env };
  if (spec.workspaceRoot) {
    env.VERITY_WORKSPACE_ROOT = spec.workspaceRoot;
  }

  const { stdout } = await execFileAsync(uvBinary, cliArgs, {
    cwd: options.cwd ?? DEFAULT_PYTHON_DIR,
    env,
    timeout: options.timeoutMs ?? 120_000,
    maxBuffer: 10 * 1024 * 1024,
  });

  const summary = JSON.parse(stdout) as PipelineSummary;
  return {
    experimentId: spec.id,
    summary,
  };
}
