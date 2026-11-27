"""Thin S3 persistence layer. S3 is the only datastore (drafts, images, topics).

With LOCAL_DATA_DIR set, the same interface is backed by the local filesystem for development.
"""
import json
import os
from typing import Any, Optional

import boto3
from botocore.exceptions import ClientError

from . import config

_s3 = None


def _client():
    global _s3
    if _s3 is None:
        _s3 = boto3.client("s3")
    return _s3


def _local(key: str) -> str:
    root = os.path.realpath(config.LOCAL_DATA_DIR)
    path = os.path.realpath(os.path.join(root, key))
    if not path.startswith(root + os.sep):
        raise ValueError("Invalid key")
    return path


def local_path(key: str) -> str:
    return _local(key)


def _local_write(key: str, data: bytes) -> None:
    path = _local(key)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(data)


def _local_read(key: str) -> Optional[bytes]:
    try:
        with open(_local(key), "rb") as f:
            return f.read()
    except FileNotFoundError:
        return None


def put_json(key: str, obj: Any) -> None:
    if config.LOCAL_DATA_DIR:
        return _local_write(key, json.dumps(obj, default=str, indent=2).encode())
    _client().put_object(
        Bucket=config.BUCKET, Key=key,
        Body=json.dumps(obj, default=str, indent=2).encode(), ContentType="application/json",
    )


def get_json(key: str, default: Optional[Any] = None) -> Any:
    if config.LOCAL_DATA_DIR:
        raw = _local_read(key)
        return default if raw is None else json.loads(raw)
    try:
        body = _client().get_object(Bucket=config.BUCKET, Key=key)["Body"].read()
        return json.loads(body)
    except ClientError as e:
        if e.response["Error"]["Code"] in ("NoSuchKey", "404"):
            return default
        raise


def put_text(key: str, text: str, content_type: str = "text/markdown") -> None:
    if config.LOCAL_DATA_DIR:
        return _local_write(key, text.encode())
    _client().put_object(Bucket=config.BUCKET, Key=key, Body=text.encode(), ContentType=content_type)


def get_text(key: str) -> str:
    if config.LOCAL_DATA_DIR:
        raw = _local_read(key)
        if raw is None:
            raise KeyError(key)
        return raw.decode()
    return _client().get_object(Bucket=config.BUCKET, Key=key)["Body"].read().decode()


def put_bytes(key: str, data: bytes, content_type: str) -> None:
    if config.LOCAL_DATA_DIR:
        return _local_write(key, data)
    _client().put_object(Bucket=config.BUCKET, Key=key, Body=data, ContentType=content_type)


def get_bytes(key: str) -> bytes:
    if config.LOCAL_DATA_DIR:
        raw = _local_read(key)
        if raw is None:
            raise KeyError(key)
        return raw
    return _client().get_object(Bucket=config.BUCKET, Key=key)["Body"].read()


def presign(key: str, expires: int = 6 * 3600) -> str:
    """Presigned GET URL. Effective lifetime is capped by the Lambda role's session credentials."""
    if config.LOCAL_DATA_DIR:
        return f"{config.LOCAL_BASE_URL}/files/{key}"
    return _client().generate_presigned_url(
        "get_object", Params={"Bucket": config.BUCKET, "Key": key}, ExpiresIn=expires
    )


def list_keys(prefix: str) -> list:
    if config.LOCAL_DATA_DIR:
        root = os.path.realpath(config.LOCAL_DATA_DIR)
        found = []
        for d, _, files in os.walk(root):
            for f in files:
                k = os.path.relpath(os.path.join(d, f), root).replace(os.sep, "/")
                if k.startswith(prefix):
                    found.append(k)
        return sorted(found)
    keys, token = [], None
    while True:
        kw = {"Bucket": config.BUCKET, "Prefix": prefix}
        if token:
            kw["ContinuationToken"] = token
        page = _client().list_objects_v2(**kw)
        keys += [o["Key"] for o in page.get("Contents", [])]
        if not page.get("IsTruncated"):
            return keys
        token = page["NextContinuationToken"]
