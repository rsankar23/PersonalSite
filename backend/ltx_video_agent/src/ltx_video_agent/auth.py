"""Cloudflare Access JWT verification for every externally reachable route."""
from __future__ import annotations

import json

import jwt
from fastapi import HTTPException, Request, status

from .settings import Settings


class AccessVerifier:
    def __init__(self, settings: Settings):
        self.audience = settings.access_audience
        self.email = settings.access_email.casefold()
        raw = settings.access_jwks_json.get_secret_value()  # validated by Settings
        self.keys = jwt.PyJWKSet.from_dict(json.loads(raw)).keys

    def verify(self, assertion: str | None) -> str:
        if not assertion:
            raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Cloudflare Access assertion required")
        try:
            header = jwt.get_unverified_header(assertion)
            key = next(item.key for item in self.keys if item.key_id == header.get("kid"))
            claims = jwt.decode(assertion, key, algorithms=[header.get("alg", "")], audience=self.audience, options={"require": ["exp", "aud", "email"]})
            email = str(claims["email"])
        except (jwt.PyJWTError, KeyError, StopIteration, ValueError, TypeError) as error:
            raise HTTPException(status.HTTP_401_UNAUTHORIZED, "invalid Cloudflare Access assertion") from error
        if email.casefold() != self.email:
            raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Access identity is not authorized")
        return email

    async def actor(self, request: Request) -> str:
        return self.verify(request.headers.get("Cf-Access-Jwt-Assertion"))
