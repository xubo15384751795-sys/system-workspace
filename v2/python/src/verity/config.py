"""Single configuration entrypoint backed by Pydantic and environment variables."""

from __future__ import annotations

import os
from pathlib import Path

from pydantic import BaseModel, ConfigDict


class Settings(BaseModel):
    """All runtime paths and external settings live here."""

    model_config = ConfigDict(frozen=True)

    workspace_root: Path = Path(".")
    data_dir: Path | None = None
    output_dir: Path | None = None
    db_path: Path | None = None
    http_timeout_s: float = 30.0
    http_max_attempts: int = 3

    @classmethod
    def from_env(cls) -> Settings:
        return cls(
            workspace_root=Path(os.environ.get("VERITY_WORKSPACE_ROOT", ".")),
            data_dir=Path(p) if (p := os.environ.get("VERITY_DATA_DIR")) else None,
            output_dir=Path(p) if (p := os.environ.get("VERITY_OUTPUT_DIR")) else None,
            db_path=Path(p) if (p := os.environ.get("VERITY_DB_PATH")) else None,
            http_timeout_s=float(os.environ.get("VERITY_HTTP_TIMEOUT_S", "30.0")),
            http_max_attempts=int(os.environ.get("VERITY_HTTP_MAX_ATTEMPTS", "3")),
        )

    def resolved_data_dir(self) -> Path:
        return self.data_dir or (self.workspace_root / "data")

    def resolved_output_dir(self) -> Path:
        return self.output_dir or (self.workspace_root / "output")

    def resolved_db_path(self) -> Path:
        return self.db_path or (self.resolved_data_dir() / "verity.db")
