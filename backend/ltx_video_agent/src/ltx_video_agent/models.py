from __future__ import annotations

from datetime import datetime
from typing import Literal
from uuid import UUID

from pydantic import BaseModel, Field

JobStatus = Literal["queued", "generating", "awaiting_review", "approved", "failed", "cancelled"]
JobStage = Literal["intake", "scene_plan", "render", "review", "complete", "failed"]


class Job(BaseModel):
    id: UUID
    owner_email: str
    prompt: str
    format: Literal["short", "long"]
    status: JobStatus
    stage: JobStage
    scene_plan: str | None
    retry_count: int
    attempt: int = 1
    created_at: datetime
    updated_at: datetime
    lease_expires_at: datetime | None = None


class Event(BaseModel):
    id: int
    job_id: UUID
    actor: str
    kind: str
    comment: str | None
    created_at: datetime
    attempt: int = 1


class Asset(BaseModel):
    id: UUID
    job_id: UUID
    original_name: str
    content_type: str
    stored_name: str
    created_at: datetime


class JobCreate(BaseModel):
    prompt: str = Field(min_length=1, max_length=4000)
    format: Literal["short", "long"] = "short"


class ReviewAction(BaseModel):
    action: Literal["approve", "deny", "retry"]
    comment: str | None = Field(default=None, max_length=2000)


class ScenePlanUpdate(BaseModel):
    scene_plan: str = Field(min_length=1, max_length=10000)


class DeliveryRequest(BaseModel):
    visibility: Literal["private", "unlisted"] = "private"
