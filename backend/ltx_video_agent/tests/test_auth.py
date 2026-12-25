import base64
import json
import time

import jwt
import pytest
from cryptography.hazmat.primitives.asymmetric import rsa
from cryptography.hazmat.primitives.serialization import Encoding, PublicFormat
from fastapi import HTTPException

from ltx_video_agent.auth import AccessVerifier
from ltx_video_agent.settings import Settings


def verifier(tmp_path):
    key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    numbers = key.public_key().public_numbers()
    b64 = lambda value: base64.urlsafe_b64encode(value.to_bytes((value.bit_length() + 7) // 8, "big")).rstrip(b"=").decode()
    jwks = json.dumps({"keys": [{"kty": "RSA", "kid": "test", "use": "sig", "alg": "RS256", "n": b64(numbers.n), "e": b64(numbers.e)}]})
    settings = Settings(
        bind_host="127.0.0.1", allowed_origin="http://localhost:8080",
        access_audience="audience", access_email="owner@example.com",
        access_jwks_json=jwks, data_root=tmp_path,
    )
    return AccessVerifier(settings), key


def token(key, **claims):
    body = {"email": "owner@example.com", "aud": "audience", "exp": time.time() + 60}
    body.update(claims)
    return jwt.encode(body, key, algorithm="RS256", headers={"kid": "test"})


def test_accepts_matching_access_assertion(tmp_path) -> None:
    auth, key = verifier(tmp_path)
    assert auth.verify(token(key)) == "owner@example.com"


@pytest.mark.parametrize("claims", [
    {"exp": time.time() - 1},
    {"aud": "other"},
    {"email": "other@example.com"},
])
def test_rejects_expired_wrong_audience_or_wrong_email(tmp_path, claims) -> None:
    auth, key = verifier(tmp_path)
    with pytest.raises(HTTPException) as error:
        auth.verify(token(key, **claims))
    assert error.value.status_code == 401
