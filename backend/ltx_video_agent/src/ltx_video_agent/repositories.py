from __future__ import annotations

import sqlite3
from datetime import UTC, datetime
from uuid import UUID, uuid4

from .database import Database
from .models import Asset, Event, Job


def now() -> str:
    return datetime.now(UTC).isoformat()


class JobRepository:
    def __init__(self, database: Database):
        self.database = database

    @staticmethod
    def _job(row: sqlite3.Row) -> Job:
        return Job.model_validate(dict(row))

    @staticmethod
    def _event(row: sqlite3.Row) -> Event:
        return Event.model_validate(dict(row))

    def create_job(self, owner_email: str, prompt: str, format: str, job_id: UUID | None = None) -> Job:
        job_id, timestamp = job_id or uuid4(), now()
        with self.database.connect() as connection:
            connection.execute(
                "INSERT INTO jobs VALUES (?, ?, ?, ?, 'queued', 'intake', NULL, 0, ?, ?)",
                (str(job_id), owner_email, prompt, format, timestamp, timestamp),
            )
            connection.execute(
                "INSERT INTO job_events (job_id, actor, kind, comment, created_at) VALUES (?, ?, 'created', NULL, ?)",
                (str(job_id), owner_email, timestamp),
            )
        return self.get_job(job_id)

    def get_job(self, job_id: UUID | str) -> Job | None:
        with self.database.connect() as connection:
            row = connection.execute("SELECT * FROM jobs WHERE id = ?", (str(job_id),)).fetchone()
        return self._job(row) if row else None

    def list_jobs(self, owner_email: str) -> list[Job]:
        with self.database.connect() as connection:
            rows = connection.execute("SELECT * FROM jobs WHERE owner_email = ? ORDER BY created_at DESC", (owner_email,)).fetchall()
        return [self._job(row) for row in rows]

    def list_events(self, job_id: UUID | str) -> list[Event]:
        with self.database.connect() as connection:
            rows = connection.execute("SELECT * FROM job_events WHERE job_id = ? ORDER BY id", (str(job_id),)).fetchall()
        return [self._event(row) for row in rows]

    def append_event(self, job_id: UUID | str, actor: str, kind: str, comment: str | None = None) -> Event:
        timestamp = now()
        with self.database.connect() as connection:
            cursor = connection.execute(
                "INSERT INTO job_events (job_id, actor, kind, comment, created_at) VALUES (?, ?, ?, ?, ?)",
                (str(job_id), actor, kind, comment, timestamp),
            )
            row = connection.execute("SELECT * FROM job_events WHERE id = ?", (cursor.lastrowid,)).fetchone()
        return self._event(row)

    def update_event(self, event_id: int, kind: str) -> None:
        try:
            with self.database.connect() as connection:
                connection.execute("UPDATE job_events SET kind = ? WHERE id = ?", (kind, event_id))
        except sqlite3.DatabaseError as error:
            raise ValueError("events are immutable") from error

    def update_scene_plan(self, job_id: UUID, actor: str, scene_plan: str) -> Job | None:
        timestamp = now()
        with self.database.connect() as connection:
            result = connection.execute("UPDATE jobs SET scene_plan=?, stage='scene_plan', updated_at=? WHERE id=?", (scene_plan, timestamp, str(job_id)))
        if not result.rowcount:
            return None
        self.append_event(job_id, actor, "scene_plan_updated")
        return self.get_job(job_id)

    def start(self, job_id: UUID, actor: str) -> Job | None:
        timestamp = now()
        with self.database.connect() as connection:
            result = connection.execute("UPDATE jobs SET status='queued', stage='scene_plan', updated_at=? WHERE id=? AND status IN ('queued','awaiting_review')", (timestamp, str(job_id)))
        if not result.rowcount:
            return None
        self.append_event(job_id, actor, "started")
        return self.get_job(job_id)

    def review(self, job_id: UUID, actor: str, action: str, comment: str | None) -> Job | None:
        job = self.get_job(job_id)
        if not job:
            return None
        if action == "retry":
            if job.retry_count >= 1:
                raise ValueError("only one retry is permitted")
            status, stage, retries = "queued", "scene_plan", 1
        elif action == "approve":
            status, stage, retries = "approved", "complete", job.retry_count
        else:
            status, stage, retries = "cancelled", "review", job.retry_count
        with self.database.connect() as connection:
            connection.execute("UPDATE jobs SET status=?, stage=?, retry_count=?, updated_at=? WHERE id=?", (status, stage, retries, now(), str(job_id)))
        self.append_event(job_id, actor, action, comment)
        return self.get_job(job_id)

    def claim_next(self, actor: str) -> UUID | None:
        """Atomically claim at most one queued job while any job is active."""
        with self.database.connect() as connection:
            connection.execute("BEGIN IMMEDIATE")
            active = connection.execute("SELECT 1 FROM jobs WHERE status = 'generating' LIMIT 1").fetchone()
            if active:
                connection.execute("COMMIT")
                return None
            row = connection.execute("SELECT id FROM jobs WHERE status = 'queued' ORDER BY created_at LIMIT 1").fetchone()
            if not row:
                connection.execute("COMMIT")
                return None
            timestamp = now()
            connection.execute("UPDATE jobs SET status='generating', stage='render', updated_at=? WHERE id=?", (timestamp, row["id"]))
            connection.execute("INSERT INTO job_events (job_id, actor, kind, comment, created_at) VALUES (?, ?, 'claimed', NULL, ?)", (row["id"], actor, timestamp))
            connection.execute("COMMIT")
            return UUID(row["id"])

    def add_asset(self, asset_id: UUID, job_id: UUID, original_name: str, content_type: str, stored_name: str) -> Asset:
        timestamp = now()
        with self.database.connect() as connection:
            connection.execute("INSERT INTO assets VALUES (?, ?, ?, ?, ?, ?)", (str(asset_id), str(job_id), original_name, content_type, stored_name, timestamp))
        return Asset(id=asset_id, job_id=job_id, original_name=original_name, content_type=content_type, stored_name=stored_name, created_at=timestamp)

    def get_asset(self, asset_id: UUID) -> Asset | None:
        with self.database.connect() as connection:
            row = connection.execute("SELECT * FROM assets WHERE id=?", (str(asset_id),)).fetchone()
        return Asset.model_validate(dict(row)) if row else None
