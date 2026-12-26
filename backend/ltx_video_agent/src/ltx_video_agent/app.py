from __future__ import annotations

import asyncio
from contextlib import asynccontextmanager
from typing import AsyncIterator

from fastapi import FastAPI, Request
from fastapi.responses import JSONResponse, Response

from .api import make_router
from .auth import AccessVerifier
from .database import Database
from .ffmpeg import FfmpegAssembler
from .notifiers import TelegramNotifier
from .rate_limit import RateLimiter
from .readiness import evaluate_render_readiness
from .repositories import JobRepository
from .runners import LtxRunner
from .settings import Settings
from .worker import VideoWorker


def create_app(settings: Settings) -> FastAPI:
    database = Database(settings.database_path)
    database.initialize()
    verifier = AccessVerifier(settings)
    repository = JobRepository(database)
    limiter = RateLimiter(settings.rate_limit_per_minute)
    readiness = lambda: evaluate_render_readiness(settings)
    notifier = TelegramNotifier.from_configuration(
        enabled=settings.telegram_enabled,
        bot_token=settings.telegram_bot_token_value,
        chat_id=settings.telegram_chat_id,
    )
    worker = VideoWorker(
        repository,
        settings.media_root,
        LtxRunner(
            runtime_path=settings.runtime_path,
            model_path=settings.model_path,
            readiness=lambda: readiness().limitations,
        ),
        FfmpegAssembler(),
        notifier,
        settings.allowed_origin,
    )
    worker_task: asyncio.Task[None] | None = None

    async def supervise_worker() -> None:
        while not worker.stop_requested:
            await asyncio.to_thread(worker.run_once)
            if not worker.stop_requested:
                await asyncio.sleep(0.25)

    @asynccontextmanager
    async def lifespan(app: FastAPI) -> AsyncIterator[None]:
        nonlocal worker_task
        worker_task = asyncio.create_task(supervise_worker(), name="ltx-video-worker")
        app.state.worker = worker
        app.state.worker_task = worker_task
        try:
            yield
        finally:
            # asyncio cancellation cannot stop a thread that is waiting on an LTX
            # subprocess. Stop that process first, then await the worker before its
            # SQLite checkpointer is closed.
            await asyncio.to_thread(worker.request_stop)
            await worker_task
            worker.close()

    app = FastAPI(
        title="LTX Video Agent",
        version="1.0",
        docs_url=None,
        redoc_url=None,
        openapi_url=None,
        lifespan=lifespan,
    )
    app.state.worker = worker

    def service_health() -> dict[str, object]:
        render = readiness()
        worker_ready = worker_task is not None and not worker_task.done()
        return {
            "status": "ready" if worker_ready and render.available else "unavailable",
            "configuration": {
                "loopback_only": True,
                "worker_ready": worker_ready,
                "renderer_available": render.available,
                "renderer_limitations": list(render.limitations),
            },
        }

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

            chunks: list[bytes] = []
            received = 0
            async for chunk in request.stream():
                received += len(chunk)
                if received > settings.max_body_bytes:
                    return JSONResponse({"detail": "request body too large"}, status_code=413)
                chunks.append(chunk)
            body = b"".join(chunks)
            request._body = body  # type: ignore[attr-defined]

            async def receive() -> dict[str, object]:
                return {"type": "http.request", "body": body, "more_body": False}

            request._receive = receive  # type: ignore[attr-defined]
            response = await call_next(request)
        if origin == settings.allowed_origin:
            response.headers["Access-Control-Allow-Origin"] = settings.allowed_origin
            response.headers["Access-Control-Allow-Methods"] = "GET, POST, PUT, OPTIONS"
            response.headers["Access-Control-Allow-Headers"] = "Content-Type, Cf-Access-Jwt-Assertion"
            response.headers["Access-Control-Allow-Credentials"] = "true"
            response.headers["Vary"] = "Origin"
        return response

    app.include_router(make_router(settings, repository, verifier, limiter, health_provider=service_health))
    return app
