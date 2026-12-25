from pathlib import Path

import pytest
from pydantic import ValidationError

from ltx_video_agent.settings import Settings


def configured(tmp_path: Path, **overrides: object) -> Settings:
    values = {
        "bind_host": "127.0.0.1",
        "allowed_origin": "http://localhost:8080",
        "access_audience": "test-audience",
        "access_email": "owner@example.com",
        "access_jwks_json": '{"keys": []}',
        "data_root": tmp_path,
    }
    values.update(overrides)
    return Settings(**values)


def test_rejects_non_loopback_bind(tmp_path: Path) -> None:
    with pytest.raises(ValidationError):
        configured(tmp_path, bind_host="0.0.0.0")


@pytest.mark.parametrize("origin", ["*", "http://localhost:0", "not-a-url", "https://example.com/path"])
def test_rejects_unapproved_or_invalid_origin(tmp_path: Path, origin: str) -> None:
    with pytest.raises(ValidationError):
        configured(tmp_path, allowed_origin=origin)


@pytest.mark.parametrize("field", ["access_audience", "access_email", "access_jwks_json"])
def test_requires_access_configuration(tmp_path: Path, field: str) -> None:
    values = configured(tmp_path).model_dump()
    values[field] = ""
    with pytest.raises(ValidationError):
        Settings(**values)


def test_data_paths_stay_under_configured_root(tmp_path: Path) -> None:
    settings = configured(tmp_path)
    assert settings.database_path == tmp_path / "state.sqlite3"
    assert settings.media_root == tmp_path / "media"
