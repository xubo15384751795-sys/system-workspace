/**
 * Core runtime contracts aligned with Python `verity/contracts.py`.
 * Python computes scientific outputs; TypeScript runtime coordinates
 * experiment specs, execution, and future workbench surfaces.
 */

export type RunMode = "official" | "fixture";
export type ModelStatus = "computed" | "unavailable" | "not_implemented";
export type JudgmentStatus = "draft" | "blocked_quality" | "blocked_fixture";
export type PublishedStatus =
  | "published_official"
  | "published_diagnostic"
  | "skipped_not_promoted";

export interface DataSnapshot {
  snapshot_id: string;
  source: string;
  mode: RunMode;
  as_of: string | null;
  captured_at: string;
  panel_path: string;
  row_count: number;
  series_count: number;
  series_ids: string[];
  date_min: string | null;
  date_max: string | null;
  vintage_date: string | null;
  sha256: string;
}

export interface MeasurementResult {
  snapshot_id: string;
  mode: RunMode;
  quality_ok: boolean;
  quality_issues: string[];
  as_of: string | null;
  neutral_pressure_status: ModelStatus;
  neutral_pressure: Record<string, unknown>;
  hmm_regime_status: ModelStatus;
  hmm_regime: Record<string, unknown>;
}

export interface JudgmentResult {
  snapshot_id: string;
  mode: RunMode;
  status: JudgmentStatus;
  official_publish_allowed: boolean;
  stance: string;
  risk_mapping_status: ModelStatus;
  summary: string;
  reasons: string[];
}

export interface PublishedRun {
  run_id: string;
  mode: RunMode;
  status: PublishedStatus;
  pointer_updated: boolean;
  artifact_dir: string;
  artifacts: Record<string, string>;
  note: string;
}

export interface PipelineSummary {
  snapshot_id: string;
  source: string;
  mode: RunMode;
  row_count: number;
  series_count: number;
  date_min: string | null;
  date_max: string | null;
  quality_ok: boolean;
  quality_issues: string[];
  neutral_pressure_status: ModelStatus;
  hmm_regime_status: ModelStatus;
  judgment_status: JudgmentStatus;
  official_publish_allowed: boolean;
  risk_mapping_status: ModelStatus;
  published_status: PublishedStatus;
  pointer_updated: boolean;
  artifact_dir: string;
}
