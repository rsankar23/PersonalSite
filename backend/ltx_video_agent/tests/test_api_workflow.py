import base64
import json
import time
from pathlib import Path

import jwt
from cryptography.hazmat.primitives.asymmetric import rsa
from fastapi.testclient import TestClient

from ltx_video_agent.app import create_app
from ltx_video_agent.database import Database
from ltx_video_agent.repositories import JobRepository
from ltx_video_agent.settings import Settings


def client_and_headers(tmp_path: Path):
    key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    numbers = key.public_key().public_numbers()
    encode = lambda value: base64.urlsafe_b64encode(value.to_bytes((value.bit_length() + 7) // 8, "big")).rstrip(b"=").decode()
    jwks = json.dumps({"keys": [{"kty": "RSA", "kid": "test", "use": "sig", "alg": "RS256", "n": encode(numbers.n), "e": encode(numbers.e)}]})
    settings = Settings(bind_host="127.0.0.1", allowed_origin="http://localhost:8080", access_audience="audience", access_email="owner@example.com", access_jwks_json=jwks, data_root=tmp_path)
    signed = jwt.encode({"email": "owner@example.com", "aud": "audience", "exp": time.time() + 60}, key, algorithm="RS256", headers={"kid": "test"})
    return TestClient(create_app(settings)), {"Cf-Access-Jwt-Assertion": signed}


def test_long_scene_plan_start_review_validation_and_history(tmp_path: Path) -> None:
    client, headers = client_and_headers(tmp_path)
    response = client.post("/v1/jobs", data={"prompt": "long form", "format": "long"}, headers=headers)
    assert response.status_code == 201, response.text
    created = response.json()["job"]
    job_id = created["id"]
    assert client.post(f"/v1/jobs/{job_id}/start", headers=headers).status_code == 409
    plan = client.put(f"/v1/jobs/{job_id}/scene-plan", json={"scene_plan": '["first", "second"]'}, headers=headers)
    assert plan.status_code == 200
    assert client.post(f"/v1/jobs/{job_id}/start", headers=headers).status_code == 200
    assert client.post(f"/v1/jobs/{job_id}/review", json={"action": "deny"}, headers=headers).status_code == 422
    events = client.get(f"/v1/jobs/{job_id}/history", headers=headers).json()["events"]
    assert [event["kind"] for event in events] == ["created", "scene_plan_updated", "started"]


def test_start_cannot_bypass_commented_manual_retry_for_terminal_or_review_jobs(tmp_path: Path) -> None:
    client, headers = client_and_headers(tmp_path)
    repository = JobRepository(Database(tmp_path / "state.sqlite3"))

    failed = client.post("/v1/jobs", data={"prompt": "failed long form", "format": "long"}, headers=headers).json()["job"]
    failed_id = failed["id"]
    assert client.put(f"/v1/jobs/{failed_id}/scene-plan", json={"scene_plan": '["scene"]'}, headers=headers).status_code == 200
    repository.fail(failed_id, "worker", "second retryable failure")
    assert client.post(f"/v1/jobs/{failed_id}/start", headers=headers).status_code == 409
    assert client.post(f"/v1/jobs/{failed_id}/review", json={"action": "retry"}, headers=headers).status_code == 422
    assert client.post(
        f"/v1/jobs/{failed_id}/review",
        json={"action": "retry", "comment": "Try after checking the local runtime."},
        headers=headers,
    ).status_code == 200

    review_ready = client.post("/v1/jobs", data={"prompt": "reviewed long form", "format": "long"}, headers=headers).json()["job"]
    review_id = review_ready["id"]
    assert client.put(f"/v1/jobs/{review_id}/scene-plan", json={"scene_plan": '["scene"]'}, headers=headers).status_code == 200
    repository.ready_for_review(review_id, "worker")
    assert client.post(f"/v1/jobs/{review_id}/start", headers=headers).status_code == 409
