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


def test_loads_documented_private_dotenv_file(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.chdir(tmp_path)
    for name in (
        "LTX_VIDEO_ALLOWED_ORIGIN",
        "LTX_VIDEO_ACCESS_AUDIENCE",
        "LTX_VIDEO_ACCESS_EMAIL",
        "LTX_VIDEO_ACCESS_JWKS_JSON",
    ):
        monkeypatch.delenv(name, raising=False)
    (tmp_path / ".env").write_text(
        "\n".join((
            "LTX_VIDEO_ALLOWED_ORIGIN=https://workspace.example",
            "LTX_VIDEO_ACCESS_AUDIENCE=test-audience",
            "LTX_VIDEO_ACCESS_EMAIL=owner@example.com",
            'LTX_VIDEO_ACCESS_JWKS_JSON={"keys": []}',
        )),
        encoding="utf-8",
    )
    settings = Settings()
    assert settings.allowed_origin == "https://workspace.example"


def test_telegram_is_disabled_without_explicit_opt_in(tmp_path: Path) -> None:
    settings = configured(tmp_path, telegram_bot_token="token", telegram_chat_id="chat")
    assert settings.telegram_enabled is False
    assert settings.redacted()["telegram_enabled"] is False


def test_telegram_requires_destination_and_token_when_enabled(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setattr("ltx_video_agent.settings.secret_or_environment", lambda *_: None)
    with pytest.raises(ValidationError, match="Telegram requires"):
        configured(tmp_path, telegram_enabled=True)
    settings = configured(tmp_path, telegram_enabled=True, telegram_bot_token="token", telegram_chat_id="chat")
    assert settings.telegram_bot_token_value == "token"
    assert settings.telegram_chat_id == "chat"
