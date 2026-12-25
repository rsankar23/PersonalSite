from __future__ import annotations

from fastapi import FastAPI, Request
from fastapi.responses import JSONResponse, Response

from .api import make_router
from .auth import AccessVerifier
from .database import Database
from .rate_limit import RateLimiter
from .repositories import JobRepository
from .settings import Settings


def create_app(settings: Settings) -> FastAPI:
    database = Database(settings.database_path)
    database.initialize()
    app = FastAPI(title="LTX Video Agent", version="1.0", docs_url=None, redoc_url=None, openapi_url=None)
    verifier = AccessVerifier(settings)
    repository = JobRepository(database)
    limiter = RateLimiter(settings.rate_limit_per_minute)

    @app.middleware("http")
    async def enforce_boundary(request: Request, call_next):
        origin = request.headers.get("origin")
        if request.method == "OPTIONS":
            response: Response = Response(status_code=204)
        else:
            length = request.headers.get("content-length")
            if length:
                try:
                    too_large = int(length) > settings.max_body_bytes
                except ValueError:
                    return JSONResponse({"detail": "invalid Content-Length"}, status_code=400)
                if too_large:
                    return JSONResponse({"detail": "request body too large"}, status_code=413)
            response = await call_next(request)
        if origin == settings.allowed_origin:
            response.headers["Access-Control-Allow-Origin"] = settings.allowed_origin
            response.headers["Access-Control-Allow-Methods"] = "GET, POST, PUT, OPTIONS"
            response.headers["Access-Control-Allow-Headers"] = "Content-Type, Cf-Access-Jwt-Assertion"
            response.headers["Vary"] = "Origin"
        return response

    app.include_router(make_router(settings, repository, verifier, limiter))
    return app
