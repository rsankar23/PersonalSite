"""Notification-only adapters. Telegram receives no workflow actions."""
from __future__ import annotations

import json
from collections.abc import Callable
from urllib.request import Request, urlopen


class TelegramNotifier:
    def __init__(self, *, send: Callable[[str], None] | None = None):
        self._send = send

    @classmethod
    def from_configuration(cls, *, enabled: bool, bot_token: str | None, chat_id: str | None) -> "TelegramNotifier":
        if not enabled:
            return cls()
        if not bot_token or not chat_id:
            raise ValueError("Telegram requires a bot token and chat ID when enabled")

        def send(message: str) -> None:
            payload = json.dumps({"chat_id": chat_id, "text": message}).encode("utf-8")
            request = Request(
                f"https://api.telegram.org/bot{bot_token}/sendMessage",
                data=payload,
                headers={"Content-Type": "application/json"},
                method="POST",
            )
            with urlopen(request, timeout=10) as response:  # noqa: S310 - fixed Telegram API endpoint
                if response.status != 200:
                    raise RuntimeError("Telegram notification request failed")

        return cls(send=send)

    def notify_review(self, *, job_id: str, review_url: str) -> bool:
        if not self._send:
            return False
        self._send(f"Video job {job_id} is ready for review: {review_url}")
        return True
