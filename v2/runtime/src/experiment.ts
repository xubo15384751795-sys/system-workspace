/**
 * Minimal experiment and run specification passed from the TypeScript runtime
 * to the Python scientific kernel (`verity.cli`).
 */

export type InputSource =
  | { kind: "fixture" }
  | { kind: "panel"; panelPath: string }
  | {
      kind: "fred";
      series?: readonly string[];
      startDate?: string;
      endDate?: string;
    };

export interface ExperimentSpec {
  id: string;
  description?: string;
  source: InputSource;
  workspaceRoot?: string;
}

export function buildCliArgs(spec: ExperimentSpec): string[] {
  const args = ["run"];
  switch (spec.source.kind) {
    case "fixture":
      args.push("--fixture");
      break;
    case "panel":
      args.push("--panel", spec.source.panelPath);
      break;
    case "fred":
      args.push("--fred");
      if (spec.source.series && spec.source.series.length > 0) {
        args.push("--series", ...spec.source.series);
      }
      if (spec.source.startDate) {
        args.push("--start-date", spec.source.startDate);
      }
      if (spec.source.endDate) {
        args.push("--end-date", spec.source.endDate);
      }
      break;
  }
  return args;
}
