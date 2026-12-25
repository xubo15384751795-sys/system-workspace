"""Minimal DAG runner using stdlib graphlib.TopologicalSorter."""

from __future__ import annotations

import time
from collections.abc import Callable
from dataclasses import dataclass, field
from graphlib import TopologicalSorter
from typing import Any


@dataclass(frozen=True)
class Step:
    name: str
    fn: Callable[[dict[str, Any]], Any]
    depends_on: tuple[str, ...] = ()
    blocking: bool = True


@dataclass
class StepResult:
    name: str
    status: str  # "ok" | "failed" | "blocked"
    duration_s: float = 0.0
    error: str | None = None
    blocked_by: list[str] = field(default_factory=list)


def run_dag(steps: list[Step], context: dict[str, Any] | None = None) -> list[StepResult]:
    """Execute steps in topological order; block descendants of failed blocking steps."""
    ctx = context if context is not None else {}
    by_name = {step.name: step for step in steps}
    if len(by_name) != len(steps):
        raise ValueError("Duplicate step names in DAG")

    graph = {step.name: set(step.depends_on) for step in steps}
    order = list(TopologicalSorter(graph).static_order())

    failed_blocking: set[str] = set()
    results: list[StepResult] = []
    for name in order:
        step = by_name[name]
        blockers = sorted(dep for dep in step.depends_on if dep in failed_blocking)
        if blockers:
            results.append(StepResult(name=name, status="blocked", blocked_by=blockers))
            if step.blocking:
                failed_blocking.add(name)
            continue

        t0 = time.monotonic()
        try:
            ctx[name] = step.fn(ctx)
            results.append(StepResult(name=name, status="ok", duration_s=time.monotonic() - t0))
        except Exception as exc:  # noqa: BLE001 — captured in step result
            results.append(
                StepResult(
                    name=name,
                    status="failed",
                    duration_s=time.monotonic() - t0,
                    error=f"{type(exc).__name__}: {exc}",
                )
            )
            if step.blocking:
                failed_blocking.add(name)

    return results
