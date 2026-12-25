from __future__ import annotations

import time
from collections import defaultdict, deque

from fastapi import HTTPException, status


class RateLimiter:
    def __init__(self, per_minute: int):
        self.per_minute = per_minute
        self._requests: dict[str, deque[float]] = defaultdict(deque)

    def check(self, identity: str) -> None:
        cutoff = time.monotonic() - 60
        entries = self._requests[identity]
        while entries and entries[0] <= cutoff:
            entries.popleft()
        if len(entries) >= self.per_minute:
            raise HTTPException(status.HTTP_429_TOO_MANY_REQUESTS, "rate limit exceeded")
        entries.append(time.monotonic())
