#!/usr/bin/env python3
"""Report local prerequisites only. This script never installs, downloads, logs in, or renders."""
from __future__ import annotations

import argparse
import json
import platform
import shutil
import sys
from pathlib import Path

from ltx_video_agent.settings import Settings


def mps_status() -> tuple[bool, str]:
    try:
        import torch  # type: ignore
    except ImportError:
        return False, "PyTorch is not installed; diagnostic does not install it"
    available = bool(torch.backends.mps.is_available())
    return available, "available" if available else "PyTorch MPS backend is unavailable"


def report() -> dict[str, object]:
    result: dict[str, object] = {
        "python": sys.version.split()[0],
        "machine": platform.machine(),
        "arm64": platform.machine() == "arm64",
        "ffmpeg": shutil.which("ffmpeg") is not None,
        "ffprobe": shutil.which("ffprobe") is not None,
        "side_effects": "none: no install, model download, login, render, or network publication was attempted",
    }
    mps, mps_reason = mps_status()
    result["mps_available"] = mps
    result["mps_reason"] = mps_reason
    try:
        settings = Settings()
        free = shutil.disk_usage(settings.data_root.parent if not settings.data_root.exists() else settings.data_root).free
        model_ready = bool(settings.model_path and settings.model_path.exists())
        runtime_ready = bool(settings.runtime_path and settings.runtime_path.exists())
        result.update({
            "configuration_ready": True,
            "data_root": str(settings.data_root),
            "available_disk_bytes": free,
            "disk_reserve_bytes": settings.disk_reserve_bytes,
            "model_path": str(settings.model_path) if settings.model_path else None,
            "runtime_path": str(settings.runtime_path) if settings.runtime_path else None,
            "model_artifacts_ready": model_ready,
            "runtime_ready": runtime_ready,
        })
        result["ltx_authorized"] = settings.ltx_authorized
        limitations = []
        if not model_ready:
            limitations.append("No configured local LTX model artifacts were found.")
        if not runtime_ready:
            limitations.append("No configured local LTX runtime was found.")
        if not settings.ltx_authorized:
            limitations.append("The owner has not confirmed that the configured LTX runtime and model are authorized for local use.")
        if free < settings.disk_reserve_bytes:
            limitations.append("Available disk is below the configured reserve.")
        if not mps:
            limitations.append(mps_reason)
        result["render_available"] = not limitations
        result["limitations"] = limitations
    except Exception as error:
        result.update({"configuration_ready": False, "render_available": False, "limitations": [f"Configuration is not ready: {error}"]})
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args()
    payload = report()
    print(json.dumps(payload, indent=2, sort_keys=True) if args.json else payload)
