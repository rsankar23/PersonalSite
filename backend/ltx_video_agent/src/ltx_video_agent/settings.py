"""Validated, local-only service configuration."""
from __future__ import annotations

from pathlib import Path
from urllib.parse import urlsplit

from pydantic import Field, SecretStr, field_validator, model_validator
from pydantic_settings import BaseSettings, SettingsConfigDict

from .secrets import secret_or_environment


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_prefix="LTX_VIDEO_", extra="ignore")

    bind_host: str = "127.0.0.1"
    port: int = Field(default=8790, ge=1, le=65535)
    allowed_origin: str
    access_audience: str
    access_email: str
    access_jwks_json: SecretStr | str | None = None
    data_root: Path = Field(default_factory=lambda: Path.home() / "Library" / "Application Support" / "LTXVideoAgent")
    max_body_bytes: int = Field(default=25 * 1024 * 1024, ge=1, le=200 * 1024 * 1024)
    max_file_bytes: int = Field(default=20 * 1024 * 1024, ge=1, le=200 * 1024 * 1024)
    max_reference_files: int = Field(default=8, ge=0, le=20)
    disk_reserve_bytes: int = Field(default=20 * 1024 * 1024 * 1024, ge=0)
    rate_limit_per_minute: int = Field(default=60, ge=1, le=1000)
    model_path: Path | None = None
    runtime_path: Path | None = None
    ltx_authorized: bool = False

    @field_validator("bind_host")
    @classmethod
    def only_loopback(cls, value: str) -> str:
        if value != "127.0.0.1":
            raise ValueError("bind_host must be exactly 127.0.0.1")
        return value

    @field_validator("allowed_origin")
    @classmethod
    def exact_origin(cls, value: str) -> str:
        parsed = urlsplit(value)
        if value == "*" or parsed.scheme not in {"http", "https"} or not parsed.hostname or parsed.path not in {"", "/"} or parsed.query or parsed.fragment or parsed.port == 0:
            raise ValueError("allowed_origin must be one exact http(s) origin")
        return value.rstrip("/")

    @field_validator("data_root", "model_path", "runtime_path", mode="before")
    @classmethod
    def expand_user_paths(cls, value: str | Path | None) -> Path | None:
        return Path(value).expanduser() if value is not None else None

    @model_validator(mode="after")
    def required_access_configuration(self) -> "Settings":
        if not self.access_audience.strip() or not self.access_email.strip():
            raise ValueError("Cloudflare Access audience and email are required")
        supplied = self.access_jwks_json
        raw = supplied.get_secret_value() if isinstance(supplied, SecretStr) else supplied
        raw = raw or secret_or_environment("access_jwks_json", "LTX_VIDEO_ACCESS_JWKS_JSON")
        if not raw:
            raise ValueError("Cloudflare Access JWKS is required (Keychain or LTX_VIDEO_ACCESS_JWKS_JSON)")
        object.__setattr__(self, "access_jwks_json", SecretStr(raw))
        return self

    @property
    def database_path(self) -> Path:
        return self.data_root / "state.sqlite3"

    @property
    def media_root(self) -> Path:
        return self.data_root / "media"

    def redacted(self) -> dict[str, object]:
        return {
            "bind_host": self.bind_host,
            "port": self.port,
            "allowed_origin": self.allowed_origin,
            "access_audience": self.access_audience,
            "access_email": self.access_email,
            "data_root": str(self.data_root),
            "max_body_bytes": self.max_body_bytes,
            "max_file_bytes": self.max_file_bytes,
            "disk_reserve_bytes": self.disk_reserve_bytes,
            "model_path": str(self.model_path) if self.model_path else None,
            "runtime_path": str(self.runtime_path) if self.runtime_path else None,
            "ltx_authorized": self.ltx_authorized,
        }
