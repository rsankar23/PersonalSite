"""Notification-only adapters. Telegram receives no workflow actions."""
from __future__ import annotations

from collections.abc import Callable


class TelegramNotifier:
    def __init__(self, *, send: Callable[[str], None] | None = None):
        self._send = send

    def notify_review(self, *, job_id: str, review_url: str) -> bool:
        if not self._send:
            return False
        self._send(f"Video job {job_id} is ready for review: {review_url}")
        return True
