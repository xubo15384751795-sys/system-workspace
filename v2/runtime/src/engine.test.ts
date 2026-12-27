import assert from "node:assert/strict";
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test from "node:test";

import { runExperiment } from "./engine.ts";
import { buildCliArgs } from "./experiment.ts";

test("buildCliArgs maps fixture, panel, and fred sources", () => {
  assert.deepEqual(
    buildCliArgs({ id: "fix", source: { kind: "fixture" } }),
    ["run", "--fixture"],
  );
  assert.deepEqual(
    buildCliArgs({
      id: "fred",
      source: {
        kind: "fred",
        series: ["SOFR", "IORB"],
        startDate: "2024-01-01",
      },
    }),
    ["run", "--fred", "--series", "SOFR", "IORB", "--start-date", "2024-01-01"],
  );
});

test("runExperiment executes Python kernel fixture end-to-end", async () => {
  const scratch = mkdtempSync(join(tmpdir(), "verity-v2-ts-"));
  try {
    const outcome = await runExperiment({
      id: "ts-smoke-fixture",
      source: { kind: "fixture" },
      workspaceRoot: scratch,
    });
    assert.equal(outcome.experimentId, "ts-smoke-fixture");
    assert.equal(outcome.summary.mode, "fixture");
    assert.equal(outcome.summary.quality_ok, true);
    assert.equal(outcome.summary.official_publish_allowed, false);
    assert.equal(outcome.summary.pointer_updated, false);
    assert.equal(outcome.summary.published_status, "published_diagnostic");
  } finally {
    rmSync(scratch, { recursive: true, force: true });
  }
});
