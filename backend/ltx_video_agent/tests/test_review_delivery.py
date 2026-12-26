import json
from pathlib import Path

import pytest

from ltx_video_agent.database import Database
from ltx_video_agent.notifiers import TelegramNotifier
from ltx_video_agent.youtube import YouTubeGateway, YouTubeNotConfiguredError


class FakeYouTubeClient:
    def __init__(self):
        self.calls: list[tuple[Path, str]] = []

    def upload(self, video: Path, visibility: str) -> str:
        self.calls.append((video, visibility))
        return "youtube-id"


def test_telegram_notifier_only_sends_review_link() -> None:
    messages: list[str] = []
    notifier = TelegramNotifier(send=messages.append)
    notifier.notify_review(job_id="job", review_url="https://workspace.example/review/job")
    assert messages == ["Video job job is ready for review: https://workspace.example/review/job"]
    assert not hasattr(notifier, "approve")


def test_telegram_notifier_is_disabled_without_opt_in() -> None:
    notifier = TelegramNotifier.from_configuration(enabled=False, bot_token="token", chat_id="chat")
    assert notifier.notify_review(job_id="job", review_url="https://workspace.example/review/job") is False


def test_configured_telegram_notifier_posts_only_review_message(monkeypatch: pytest.MonkeyPatch) -> None:
    requests = []

    class Response:
        status = 200

        def __enter__(self):
            return self

        def __exit__(self, *_):
            return False

    def fake_urlopen(request, timeout):
        requests.append((request, timeout))
        return Response()

    monkeypatch.setattr("ltx_video_agent.notifiers.urlopen", fake_urlopen)
    notifier = TelegramNotifier.from_configuration(enabled=True, bot_token="token", chat_id="42")
    assert notifier.notify_review(job_id="job", review_url="https://workspace.example/review/job") is True
    request, timeout = requests[0]
    assert request.full_url == "https://api.telegram.org/bottoken/sendMessage"
    assert timeout == 10
    assert json.loads(request.data) == {
        "chat_id": "42",
        "text": "Video job job is ready for review: https://workspace.example/review/job",
    }


def test_youtube_requires_explicit_approval_and_safe_visibility(tmp_path: Path) -> None:
    video = tmp_path / "output.mp4"
    video.write_bytes(b"video")
    client = FakeYouTubeClient()
    gateway = YouTubeGateway(client=client)
    with pytest.raises(PermissionError):
        gateway.deliver(approved=False, video=video, visibility="private")
    with pytest.raises(ValueError):
        gateway.deliver(approved=True, video=video, visibility="public")
    assert gateway.deliver(approved=True, video=video, visibility="unlisted") == "youtube-id"
    assert client.calls == [(video, "unlisted")]


def test_youtube_without_config_keeps_manual_package(tmp_path: Path) -> None:
    with pytest.raises(YouTubeNotConfiguredError):
        YouTubeGateway.from_configuration(None)


def test_app_wires_enabled_telegram_to_worker_with_only_review_url(
    monkeypatch: pytest.MonkeyPatch, tmp_path: Path,
) -> None:
    from ltx_video_agent.app import create_app
    from ltx_video_agent.settings import Settings

    messages: list[str] = []
    notifier = TelegramNotifier(send=messages.append)
    monkeypatch.setattr(
        TelegramNotifier,
        "from_configuration",
        classmethod(lambda cls, **_: notifier),
    )
    monkeypatch.setattr("ltx_video_agent.app.AccessVerifier", lambda _: object())

    class FakeRunner:
        def render(self, *, output_path: Path, **_) -> Path:
            output_path.parent.mkdir(parents=True, exist_ok=True)
            output_path.write_bytes(b"video")
            return output_path

    class FakeAssembler:
        def assemble(self, *, output_path: Path, **_) -> Path:
            output_path.write_bytes(b"assembled")
            return output_path

        def manual_package(self, *, job_id: str, media_root: Path, **_) -> Path:
            package = media_root / job_id / "manual-publish"
            package.mkdir(parents=True, exist_ok=True)
            return package

    app = create_app(Settings(
        allowed_origin="https://workspace.example",
        access_audience="audience",
        access_email="owner@example.com",
        access_jwks_json='{"keys": []}',
        data_root=tmp_path,
        telegram_enabled=True,
        telegram_bot_token="token",
        telegram_chat_id="chat",
    ))
    worker = app.state.worker
    worker.runner = FakeRunner()
    worker.assembler = FakeAssembler()
    job = worker.repository.create_job("owner@example.com", "prompt", "short")
    try:
        assert worker.run_once() == job.id
    finally:
        worker.close()

    assert messages == [
        f"Video job {job.id} is ready for review: "
        f"https://workspace.example/workspace/youtube?job={job.id}",
    ]
