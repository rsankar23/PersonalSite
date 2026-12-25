from pathlib import Path

import pytest

from ltx_video_agent.database import Database
from ltx_video_agent.notifiers import TelegramNotifier
from ltx_video_agent.repositories import JobRepository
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
