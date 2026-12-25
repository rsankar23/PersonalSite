#!/usr/bin/env python3
"""Conditional local-only LTX smoke render. It never downloads or authenticates."""
from __future__ import annotations

import argparse
import json
import sys
from uuid import uuid4

from diagnose import report
from ltx_video_agent.runners import LtxRunner
from ltx_video_agent.settings import Settings


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--report-only-on-failure", action="store_true")
    args = parser.parse_args()
    diagnostic = report()
    if not diagnostic.get("render_available"):
        print(json.dumps({"smoke": "not_run", "diagnostic": diagnostic}, indent=2, sort_keys=True))
        return 0
    settings = Settings()
    job_id = f"smoke-{uuid4()}"
    output = settings.media_root / job_id / "smoke.mp4"
    try:
        LtxRunner(runtime_path=settings.runtime_path, model_path=settings.model_path).render(
            job_id=job_id,
            prompt="A one-second neutral local diagnostic clip.",
            output_path=output,
        )
    except Exception as error:
        print(json.dumps({"smoke": "failed", "error": str(error), "output": str(output)}, indent=2))
        return 1
    print(json.dumps({"smoke": "passed", "output": str(output)}, indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main())
