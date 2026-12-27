"""Judgment: evaluate quality/mode/completeness gates without fabricating calls."""

from __future__ import annotations

from verity.contracts import JudgmentResult, MeasurementResult


def evaluate(measurement: MeasurementResult) -> JudgmentResult:
    """Apply minimal gate rules to a MeasurementResult.

    - Quality failure blocks official judgment and stops promotion.
    - Test fixture runs are never allowed to publish as official judgment.
    - Runs where core research models (neutral pressure / HMM / risk mapping)
      are not yet implemented are kept diagnostic and never overwrite ``current``.
    """
    if not measurement.quality_ok:
        return JudgmentResult(
            snapshot_id=measurement.snapshot_id,
            mode=measurement.mode,
            status="blocked_quality",
            official_publish_allowed=False,
            stance="blocked",
            risk_mapping_status="not_implemented",
            summary="Measurement quality failed; formal judgment stopped.",
            reasons=list(measurement.quality_issues),
        )

    if measurement.mode == "fixture":
        return JudgmentResult(
            snapshot_id=measurement.snapshot_id,
            mode=measurement.mode,
            status="blocked_fixture",
            official_publish_allowed=False,
            stance="not_implemented",
            risk_mapping_status="not_implemented",
            summary="Fixture run validated the pipeline only; not eligible for official publication.",
            reasons=["mode=fixture cannot be published as an official market judgment"],
        )

    models_ready = (
        measurement.neutral_pressure_status == "computed"
        and measurement.hmm_regime_status == "computed"
    )
    reasons = [
        f"neutral_pressure={measurement.neutral_pressure_status}",
        f"hmm_regime={measurement.hmm_regime_status}",
        "risk_mapping=not_implemented",
    ]
    if not models_ready:
        return JudgmentResult(
            snapshot_id=measurement.snapshot_id,
            mode=measurement.mode,
            status="draft",
            official_publish_allowed=False,
            stance="not_implemented",
            risk_mapping_status="not_implemented",
            summary=(
                "Raw snapshot passed quality checks, but research models are not "
                "implemented yet; stored as diagnostic without advancing current."
            ),
            reasons=reasons,
        )

    return JudgmentResult(
        snapshot_id=measurement.snapshot_id,
        mode=measurement.mode,
        status="draft",
        official_publish_allowed=True,
        stance="not_implemented",
        risk_mapping_status="not_implemented",
        summary="Official snapshot passed quality checks and core models.",
        reasons=reasons,
    )
