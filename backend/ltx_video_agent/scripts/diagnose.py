#!/usr/bin/env python3
"""Report local prerequisites only. This script never installs, downloads, logs in, or renders."""
from __future__ import annotations

import argparse
import json
import platform
import shutil
import sys

from ltx_video_agent.readiness import evaluate_render_readiness, mps_available
from ltx_video_agent.settings import Settings


def report() -> dict[str, object]:
    result: dict[str, object] = {
        "python": sys.version.split()[0],
        "machine": platform.machine(),
        "arm64": platform.machine() == "arm64",
        "ffmpeg": shutil.which("ffmpeg") is not None,
        "ffprobe": shutil.which("ffprobe") is not None,
        "side_effects": "none: no install, model download, login, render, or network publication was attempted",
    }
    mps, mps_reason = mps_available()
    result["mps_available"] = mps
    result["mps_reason"] = mps_reason
    try:
        settings = Settings()
        readiness = evaluate_render_readiness(settings)
        result.update({
            "configuration_ready": True,
            "data_root": str(settings.data_root),
            "available_disk_bytes": readiness.available_disk_bytes,
            "disk_reserve_bytes": settings.disk_reserve_bytes,
            "model_path": str(settings.model_path) if settings.model_path else None,
            "runtime_path": str(settings.runtime_path) if settings.runtime_path else None,
            "model_artifacts_ready": bool(settings.model_path and settings.model_path.exists()),
            "runtime_ready": bool(settings.runtime_path and settings.runtime_path.is_file()),
            "ltx_authorized": settings.ltx_authorized,
            "render_available": readiness.available,
            "limitations": list(readiness.limitations),
        })
    except Exception as error:
        result.update({"configuration_ready": False, "render_available": False, "limitations": [f"Configuration is not ready: {error}"]})
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args()
    payload = report()
    print(json.dumps(payload, indent=2, sort_keys=True) if args.json else payload)
