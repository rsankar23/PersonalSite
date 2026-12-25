"""Versioned HTTP contract. Routes only record truthful durable state; no renderer runs here."""
from __future__ import annotations

from pathlib import Path
from uuid import UUID, uuid4

from fastapi import APIRouter, Depends, File, Form, HTTPException, Request, Response, UploadFile, status
from fastapi.responses import FileResponse

from .auth import AccessVerifier
from .media import MediaError, ensure_disk_capacity, store_reference_files
from .models import JobCreate, ReviewAction, ScenePlanUpdate
from .rate_limit import RateLimiter
from .repositories import JobRepository
from .settings import Settings


def make_router(settings: Settings, repository: JobRepository, verifier: AccessVerifier, limiter: RateLimiter) -> APIRouter:
    router = APIRouter(prefix="/v1")

    async def actor(request: Request) -> str:
        identity = await verifier.actor(request)
        limiter.check(identity)
        return identity

    def owned_job(job_id: str, owner: str):
        try:
            identifier = UUID(job_id)
        except ValueError as error:
            raise HTTPException(status.HTTP_404_NOT_FOUND, "job not found") from error
        job = repository.get_job(identifier)
        if not job or job.owner_email.casefold() != owner.casefold():
            raise HTTPException(status.HTTP_404_NOT_FOUND, "job not found")
        return job

    @router.get("/health")
    def health(owner: str = Depends(actor)) -> dict[str, object]:
        return {"status": "ready", "configuration": {"loopback_only": True, "renderer_available": False}, "actor": owner}

    @router.get("/configuration")
    def configuration(_: str = Depends(actor)) -> dict[str, object]:
        return {"configuration": settings.redacted()}

    @router.get("/jobs")
    def list_jobs(owner: str = Depends(actor)) -> dict[str, object]:
        return {"jobs": [job.model_dump(mode="json") for job in repository.list_jobs(owner)]}

    @router.post("/jobs", status_code=status.HTTP_201_CREATED)
    async def create_job(
        prompt: str = Form(...),
        format: str = Form("short"),
        references: list[UploadFile] = File(default=[]),
        owner: str = Depends(actor),
    ) -> dict[str, object]:
        try:
            payload = JobCreate(prompt=prompt, format=format)
            if len(references) > settings.max_reference_files:
                raise MediaError("too many reference files")
            uploads = [(upload.filename or "", upload.content_type or "", await upload.read(settings.max_file_bytes + 1)) for upload in references]
            if any(len(item[2]) > settings.max_file_bytes for item in uploads):
                raise MediaError("reference file exceeds the configured limit")
            ensure_disk_capacity(settings.media_root, sum(len(item[2]) for item in uploads), settings.disk_reserve_bytes)
            job_id = uuid4()
            assets = store_reference_files(
                settings.media_root, str(job_id), uploads, max_file_bytes=settings.max_file_bytes,
                max_files=settings.max_reference_files, disk_reserve_bytes=settings.disk_reserve_bytes,
            )
            job = repository.create_job(owner, payload.prompt, payload.format, job_id)
            for asset in assets:
                repository.add_asset(asset.id, job.id, asset.original_name, asset.content_type, asset.path.name)
        except MediaError as error:
            raise HTTPException(status.HTTP_422_UNPROCESSABLE_ENTITY, str(error)) from error
        return {"job": job.model_dump(mode="json")}

    @router.get("/jobs/{job_id}")
    def get_job(job_id: str, owner: str = Depends(actor)) -> dict[str, object]:
        return {"job": owned_job(job_id, owner).model_dump(mode="json")}

    @router.get("/jobs/{job_id}/history")
    def history(job_id: str, owner: str = Depends(actor)) -> dict[str, object]:
        job = owned_job(job_id, owner)
        return {"events": [event.model_dump(mode="json") for event in repository.list_events(job.id)]}

    @router.put("/jobs/{job_id}/scene-plan")
    def update_scene_plan(job_id: str, update: ScenePlanUpdate, owner: str = Depends(actor)) -> dict[str, object]:
        job = owned_job(job_id, owner)
        updated = repository.update_scene_plan(job.id, owner, update.scene_plan)
        return {"job": updated.model_dump(mode="json")}

    @router.post("/jobs/{job_id}/start")
    def start(job_id: str, owner: str = Depends(actor)) -> dict[str, object]:
        job = owned_job(job_id, owner)
        updated = repository.start(job.id, owner)
        if not updated:
            raise HTTPException(status.HTTP_409_CONFLICT, "job cannot be started in its current state")
        return {"job": updated.model_dump(mode="json")}

    @router.post("/jobs/{job_id}/review")
    def review(job_id: str, action: ReviewAction, owner: str = Depends(actor)) -> dict[str, object]:
        job = owned_job(job_id, owner)
        try:
            updated = repository.review(job.id, owner, action.action, action.comment)
        except ValueError as error:
            raise HTTPException(status.HTTP_409_CONFLICT, str(error)) from error
        return {"job": updated.model_dump(mode="json")}

    @router.get("/assets/{asset_id}")
    def asset(asset_id: str, owner: str = Depends(actor)) -> Response:
        try:
            identifier = UUID(asset_id)
        except ValueError as error:
            raise HTTPException(status.HTTP_404_NOT_FOUND, "asset not found") from error
        stored = repository.get_asset(identifier)
        if not stored:
            raise HTTPException(status.HTTP_404_NOT_FOUND, "asset not found")
        job = repository.get_job(stored.job_id)
        if not job or job.owner_email.casefold() != owner.casefold():
            raise HTTPException(status.HTTP_404_NOT_FOUND, "asset not found")
        path = (settings.media_root / str(stored.job_id) / stored.stored_name).resolve()
        if not path.is_relative_to(settings.media_root.resolve()) or not path.is_file():
            raise HTTPException(status.HTTP_404_NOT_FOUND, "asset not found")
        return FileResponse(Path(path), media_type=stored.content_type, filename=stored.original_name)

    return router
