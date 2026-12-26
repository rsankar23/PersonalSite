import base64
import json
import time
from pathlib import Path

import jwt
from cryptography.hazmat.primitives.asymmetric import rsa
from fastapi.testclient import TestClient

from ltx_video_agent.app import create_app
from ltx_video_agent.settings import Settings


def app_and_token(tmp_path: Path):
    key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    numbers = key.public_key().public_numbers()
    encode = lambda value: base64.urlsafe_b64encode(value.to_bytes((value.bit_length() + 7) // 8, "big")).rstrip(b"=").decode()
    jwks = json.dumps({"keys": [{"kty": "RSA", "kid": "test", "use": "sig", "alg": "RS256", "n": encode(numbers.n), "e": encode(numbers.e)}]})
    settings = Settings(
        bind_host="127.0.0.1", allowed_origin="http://localhost:8080",
        access_audience="audience", access_email="owner@example.com", access_jwks_json=jwks,
        data_root=tmp_path, max_body_bytes=128, rate_limit_per_minute=2,
    )
    app = create_app(settings)
    signed = jwt.encode({"email": "owner@example.com", "aud": "audience", "exp": time.time() + 60}, key, algorithm="RS256", headers={"kid": "test"})
    return TestClient(app), {"Cf-Access-Jwt-Assertion": signed}


def test_rejects_unauthenticated_api_and_asset_requests(tmp_path: Path) -> None:
    client, _ = app_and_token(tmp_path)
    assert client.get("/v1/health").status_code == 401
    assert client.get("/v1/assets/not-an-id").status_code == 401


def test_only_approved_origin_can_use_credentialed_cors(tmp_path: Path) -> None:
    client, headers = app_and_token(tmp_path)
    allowed = client.get("/v1/health", headers={**headers, "Origin": "http://localhost:8080"})
    preflight = client.options("/v1/health", headers={"Origin": "http://localhost:8080"})
    denied = client.get("/v1/health", headers={**headers, "Origin": "https://evil.example"})
    assert allowed.headers["access-control-allow-origin"] == "http://localhost:8080"
    assert allowed.headers["access-control-allow-credentials"] == "true"
    assert preflight.headers["access-control-allow-credentials"] == "true"
    assert "access-control-allow-origin" not in denied.headers
    assert "access-control-allow-credentials" not in denied.headers


def test_body_and_rate_limits_and_uuid_paths(tmp_path: Path) -> None:
    client, headers = app_and_token(tmp_path)
    assert client.post("/v1/jobs", content=b"x" * 129, headers=headers).status_code == 413
    assert client.get("/v1/jobs/not-a-uuid", headers=headers).status_code == 404
    assert client.get("/v1/health", headers=headers).status_code == 200
    assert client.get("/v1/health", headers=headers).status_code == 429


def test_headerless_request_body_is_limited(tmp_path: Path) -> None:
    client, headers = app_and_token(tmp_path)
    request = client.build_request("POST", "/v1/jobs", content=b"x" * 129, headers=headers)
    request.headers.pop("content-length", None)
    response = client.send(request)
    assert response.status_code == 413
