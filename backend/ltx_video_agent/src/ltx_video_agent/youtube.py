"""Explicit-delivery YouTube adapter with no default OAuth or network behavior."""
from __future__ import annotations

from pathlib import Path
from typing import Protocol
from .secrets import secret_or_environment


class YouTubeNotConfiguredError(RuntimeError):
    pass


class YouTubeClient(Protocol):
    def upload(self, video: Path, visibility: str) -> str: ...


class YouTubeGateway:
    def __init__(self, *, client: YouTubeClient | None):
        self._client = client

    @classmethod
    def from_configuration(cls, token: str | None = None) -> "YouTubeGateway":
        # Reading an owner-supplied secret never initiates an OAuth login. A
        # process must still inject a client before an explicit delivery call.
        token = token or secret_or_environment("youtube_oauth_token", "LTX_VIDEO_YOUTUBE_OAUTH_TOKEN")
        if not token:
            raise YouTubeNotConfiguredError("YouTube OAuth is not configured; use the manual-publish package")
        raise YouTubeNotConfiguredError("a configured YouTube client is required for delivery")

    def deliver(self, *, approved: bool, video: Path, visibility: str) -> str:
        if not approved:
            raise PermissionError("YouTube delivery requires explicit approved status")
        if visibility not in {"private", "unlisted"}:
            raise ValueError("YouTube visibility must be private or unlisted")
        if not self._client:
            raise YouTubeNotConfiguredError("YouTube OAuth is not configured; use the manual-publish package")
        return self._client.upload(video, visibility)
