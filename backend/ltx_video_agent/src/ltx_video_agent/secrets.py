"""Read local secrets without ever printing their values."""
from __future__ import annotations

import os
import subprocess

KEYCHAIN_SERVICE = "com.revathsankar.ltx-video-agent"


def keychain_value(account: str) -> str | None:
    """Return a Keychain value, or None when the item is absent/unavailable."""
    try:
        result = subprocess.run(
            ["/usr/bin/security", "find-generic-password", "-s", KEYCHAIN_SERVICE, "-a", account, "-w"],
            capture_output=True,
            text=True,
            timeout=2,
            check=False,
        )
    except (FileNotFoundError, subprocess.SubprocessError):
        return None
    return result.stdout.strip() if result.returncode == 0 and result.stdout.strip() else None


def secret_or_environment(account: str, environment: str) -> str | None:
    """Prefer Keychain; environment fallback keeps unattended launchd use possible."""
    return keychain_value(account) or os.getenv(environment)
