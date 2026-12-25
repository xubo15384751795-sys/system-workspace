"""Single configuration entrypoint backed by pydantic-settings."""

from __future__ import annotations

from pathlib import Path

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    """All runtime paths and external settings live here."""

    model_config = SettingsConfigDict(
        env_prefix="VERITY_",
        env_file=".env",
        env_file_encoding="utf-8",
        extra="ignore",
    )

    workspace_root: Path = Path(".")
    data_dir: Path | None = None
    output_dir: Path | None = None
    db_path: Path | None = None
    http_timeout_s: float = 30.0
    http_max_attempts: int = 3

    def resolved_data_dir(self) -> Path:
        return self.data_dir or (self.workspace_root / "var" / "data")

    def resolved_output_dir(self) -> Path:
        return self.output_dir or (self.workspace_root / "var" / "output")

    def resolved_db_path(self) -> Path:
        return self.db_path or (self.resolved_data_dir() / "verity.db")
