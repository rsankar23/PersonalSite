"""Bedrock wrappers: Claude Opus 5.5 (adaptive thinking) for text, Stable Image Ultra for images."""
import base64
import json
import re
from typing import Optional

import boto3
from botocore.config import Config

from . import config, pricing

_runtime = None
_image_runtime = None


def _rt():
    global _runtime
    if _runtime is None:
        _runtime = boto3.client(
            "bedrock-runtime", region_name=config.REGION,
            config=Config(read_timeout=900, retries={"max_attempts": 4, "mode": "adaptive"}),
        )
    return _runtime


def _img_rt():
    global _image_runtime
    if _image_runtime is None:
        _image_runtime = boto3.client(
            "bedrock-runtime", region_name=config.IMAGE_REGION,
            config=Config(read_timeout=180, retries={"max_attempts": 3, "mode": "adaptive"}),
        )
    return _image_runtime


def generate(system: str, user: str, model_id: str, effort: str, max_tokens: int,
             meter: Optional[pricing.Meter] = None) -> str:
    """Single-turn generation with adaptive thinking.

    Streams the response so long reasoning + long output does not hit an idle read timeout.
    Thinking tokens count against max_tokens, so callers must size it for both. Actual token usage
    is added to `meter` even when the call fails on max_tokens, since that output is still billed.
    """
    resp = _rt().converse_stream(
        modelId=model_id,
        system=[{"text": system}],
        messages=[{"role": "user", "content": [{"text": user}]}],
        inferenceConfig={"maxTokens": max_tokens},
        additionalModelRequestFields={
            "thinking": {"type": "adaptive"},
            "output_config": {"effort": effort},
        },
    )
    parts, stop = [], None
    for event in resp["stream"]:
        if "contentBlockDelta" in event:
            delta = event["contentBlockDelta"]["delta"]
            if "text" in delta:
                parts.append(delta["text"])
        elif "messageStop" in event:
            stop = event["messageStop"].get("stopReason")
        elif "metadata" in event and meter is not None:
            u = event["metadata"].get("usage", {})
            meter.add(u.get("inputTokens", 0), u.get("outputTokens", 0))
    if stop == "max_tokens":
        raise RuntimeError(
            "Model hit its token cap before finishing (thinking counts toward it). The partial output was "
            "billed. Try a higher profile or simpler feedback."
        )
    return "".join(parts)


def extract_tag(text: str, tag: str) -> Optional[str]:
    m = re.search(rf"<{tag}>(.*?)</{tag}>", text, re.DOTALL)
    return m.group(1).strip() if m else None


def parse_json(blob: str):
    blob = blob.strip()
    blob = re.sub(r"^```(?:json)?\s*|\s*```$", "", blob)
    return json.loads(blob)


NEGATIVE_PROMPT = (
    "text, words, letters, captions, watermark, logo, signature, distorted hands, "
    "low resolution, blurry, cluttered, stock photo people"
)


def generate_image(prompt: str, model_id: str, aspect_ratio: str = "16:9") -> bytes:
    body = {
        "prompt": prompt,
        "negative_prompt": NEGATIVE_PROMPT,
        "aspect_ratio": aspect_ratio,
        "output_format": "png",
    }
    resp = _img_rt().invoke_model(
        modelId=model_id, body=json.dumps(body),
        contentType="application/json", accept="application/json",
    )
    payload = json.loads(resp["body"].read())
    reason = (payload.get("finish_reasons") or [None])[0]
    if reason or not payload.get("images"):
        raise RuntimeError(f"Image generation rejected: {reason or 'no image returned'}")
    return base64.b64decode(payload["images"][0])
