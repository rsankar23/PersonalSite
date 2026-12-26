"""Versioned HTTP contract. Routes only record truthful durable state; no renderer runs here."""
from __future__ import annotations

from collections.abc import Callable
from pathlib import Path
from uuid import UUID, uuid4

from fastapi import APIRouter, Depends, File, Form, HTTPException, Request, Response, UploadFile, status
from fastapi.responses import FileResponse

from .auth import AccessVerifier
from .media import MediaError, ensure_disk_capacity, store_reference_files
from .models import DeliveryRequest, JobCreate, ReviewAction, ScenePlanUpdate
from .youtube import YouTubeGateway
from .rate_limit import RateLimiter
from .repositories import JobRepository
from .settings import Settings


def make_router(
    settings: Settings,
    repository: JobRepository,
    verifier: AccessVerifier,
    limiter: RateLimiter,
    youtube: YouTubeGateway | None = None,
    health_provider: Callable[[], dict[str, object]] | None = None,
) -> APIRouter:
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
        payload = health_provider() if health_provider else {
            "status": "ready",
            "configuration": {"loopback_only": True, "renderer_available": False},
        }
        payload["actor"] = owner
        return payload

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
        job = owned_job(job_id, owner)
        output_path = (settings.media_root / str(job.id) / f"attempt-{job.attempt:04d}" / "output.mp4").resolve()
        output_available = (
            job.status in {"awaiting_review", "approved"}
            and output_path.is_relative_to(settings.media_root.resolve())
            and output_path.is_file()
        )
        return {
            "job": job.model_dump(mode="json"),
            "assets": [asset.model_dump(mode="json") for asset in repository.list_assets(job.id)],
            "output_available": output_available,
        }

    @router.get("/jobs/{job_id}/history")
    def history(job_id: str, owner: str = Depends(actor)) -> dict[str, object]:
        job = owned_job(job_id, owner)
        return {"events": [event.model_dump(mode="json") for event in repository.list_events(job.id)]}

    @router.put("/jobs/{job_id}/scene-plan")
    def update_scene_plan(job_id: str, update: ScenePlanUpdate, owner: str = Depends(actor)) -> dict[str, object]:
        job = owned_job(job_id, owner)
        try:
            updated = repository.update_scene_plan(job.id, owner, update.scene_plan)
        except ValueError as error:
            raise HTTPException(status.HTTP_422_UNPROCESSABLE_ENTITY, str(error)) from error
        if not updated:
            raise HTTPException(status.HTTP_409_CONFLICT, "scene plan cannot be updated in the current state")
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
            raise HTTPException(status.HTTP_422_UNPROCESSABLE_ENTITY, str(error)) from error
        return {"job": updated.model_dump(mode="json")}

    @router.get("/jobs/{job_id}/output")
    def output(job_id: str, owner: str = Depends(actor)) -> Response:
        job = owned_job(job_id, owner)
        path = (settings.media_root / str(job.id) / f"attempt-{job.attempt:04d}" / "output.mp4").resolve()
        if job.status not in {"awaiting_review", "approved"} or not path.is_relative_to(settings.media_root.resolve()) or not path.is_file():
            raise HTTPException(status.HTTP_404_NOT_FOUND, "output not found")
        return FileResponse(path, media_type="video/mp4", filename=f"{job.id}.mp4")

    @router.post("/jobs/{job_id}/deliver")
    def deliver(job_id: str, request: DeliveryRequest, owner: str = Depends(actor)) -> dict[str, object]:
        job = owned_job(job_id, owner)
        if job.status != "approved":
            raise HTTPException(status.HTTP_409_CONFLICT, "job requires explicit web approval before delivery")
        output_path = settings.media_root / str(job.id) / f"attempt-{job.attempt:04d}" / "output.mp4"
        package = settings.media_root / str(job.id) / f"attempt-{job.attempt:04d}" / "manual-publish"
        if not output_path.is_file() or not package.is_dir():
            raise HTTPException(status.HTTP_409_CONFLICT, "validated output and manual-publish package are required")
        if youtube is None:
            repository.record_delivery(job.id, request.visibility, "manual_package", str(package))
            return {"delivery": "manual_package", "package": str(package)}
        repository.record_delivery(job.id, request.visibility, "attempted")
        try:
            result = youtube.deliver(approved=True, video=output_path, visibility=request.visibility)
        except Exception as error:
            repository.record_delivery(job.id, request.visibility, "failed", str(error))
            raise HTTPException(status.HTTP_502_BAD_GATEWAY, "delivery failed; use the manual-publish package") from error
        repository.record_delivery(job.id, request.visibility, "completed", result)
        return {"delivery": "completed", "result": result}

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
