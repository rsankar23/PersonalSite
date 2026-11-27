"""Credentials for Medium and LinkedIn, stored as one JSON secret in Secrets Manager."""
import json
import os

import boto3

from . import config

_cache = None


def get() -> dict:
    global _cache
    if _cache is None and config.LOCAL_DATA_DIR:
        # Local dev: .env values, plus anything scripts/linkedin_auth.py --local saved to secrets.json.
        path = os.path.join(config.LOCAL_DATA_DIR, "secrets.json")
        saved = json.load(open(path)) if os.path.exists(path) else {}
        _cache = {"api_key": os.environ.get("LOCAL_API_KEY", "dev-key"),
                  **({"medium_token": os.environ["MEDIUM_TOKEN"]} if os.environ.get("MEDIUM_TOKEN") else {}),
                  **saved}
    if _cache is None:
        raw = boto3.client("secretsmanager").get_secret_value(SecretId=config.SECRET_ARN)["SecretString"]
        _cache = json.loads(raw or "{}")
    return _cache
