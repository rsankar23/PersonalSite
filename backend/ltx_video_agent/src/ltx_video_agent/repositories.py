from __future__ import annotations

import json
import sqlite3
from datetime import UTC, datetime, timedelta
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

    @staticmethod
    def _record_version(connection: sqlite3.Connection, job_id: UUID | str, timestamp: str) -> None:
        row = connection.execute("SELECT * FROM jobs WHERE id = ?", (str(job_id),)).fetchone()
        version = connection.execute("SELECT COALESCE(MAX(version), 0) + 1 FROM job_versions WHERE job_id = ?", (str(job_id),)).fetchone()[0]
        connection.execute(
            "INSERT INTO job_versions (job_id, version, snapshot, created_at) VALUES (?, ?, ?, ?)",
            (str(job_id), version, json.dumps(dict(row), sort_keys=True), timestamp),
        )

    @classmethod
    def _transition(
        cls, connection: sqlite3.Connection, job_id: UUID | str, *, actor: str, kind: str,
        status: str | None = None, stage: str | None = None, comment: str | None = None,
        retry_count: int | None = None, lease_expires_at: str | None = None,
        lease_owner: str | None = None,
    ) -> None:
        timestamp = now()
        current = connection.execute("SELECT * FROM jobs WHERE id = ?", (str(job_id),)).fetchone()
        if not current:
            raise ValueError("job not found")
        connection.execute(
            "UPDATE jobs SET status=?, stage=?, retry_count=?, lease_expires_at=?, lease_owner=?, updated_at=? WHERE id=?",
            (
                status if status is not None else current["status"],
                stage if stage is not None else current["stage"],
                retry_count if retry_count is not None else current["retry_count"],
                lease_expires_at, lease_owner, timestamp, str(job_id),
            ),
        )
        cls._record_version(connection, job_id, timestamp)
        connection.execute(
            "INSERT INTO job_events (job_id, actor, kind, comment, attempt, created_at) VALUES (?, ?, ?, ?, ?, ?)",
            (str(job_id), actor, kind, comment, current["attempt"], timestamp),
        )

    def create_job(self, owner_email: str, prompt: str, format: str, job_id: UUID | None = None) -> Job:
        job_id, timestamp = job_id or uuid4(), now()
        with self.database.connect() as connection:
            connection.execute("BEGIN IMMEDIATE")
            connection.execute(
                "INSERT INTO jobs (id, owner_email, prompt, format, status, stage, scene_plan, retry_count, attempt, created_at, updated_at, lease_expires_at) VALUES (?, ?, ?, ?, 'queued', 'intake', NULL, 0, 1, ?, ?, NULL)",
                (str(job_id), owner_email, prompt, format, timestamp, timestamp),
            )
            connection.execute("INSERT INTO job_attempts (job_id, attempt, created_at) VALUES (?, 1, ?)", (str(job_id), timestamp))
            self._record_version(connection, job_id, timestamp)
            connection.execute(
                "INSERT INTO job_events (job_id, actor, kind, comment, attempt, created_at) VALUES (?, ?, 'created', NULL, 1, ?)",
                (str(job_id), owner_email, timestamp),
            )
            connection.execute("COMMIT")
        return self.get_job(job_id)  # type: ignore[return-value]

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
            attempt = connection.execute("SELECT attempt FROM jobs WHERE id = ?", (str(job_id),)).fetchone()
            if not attempt:
                raise ValueError("job not found")
            cursor = connection.execute(
                "INSERT INTO job_events (job_id, actor, kind, comment, attempt, created_at) VALUES (?, ?, ?, ?, ?, ?)",
                (str(job_id), actor, kind, comment, attempt["attempt"], timestamp),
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
        try:
            scenes = json.loads(scene_plan)
        except json.JSONDecodeError as error:
            raise ValueError("scene plan must be a JSON array of non-empty scene prompts") from error
        if not isinstance(scenes, list) or not scenes or not all(isinstance(scene, str) and scene.strip() for scene in scenes):
            raise ValueError("scene plan must be a JSON array of non-empty scene prompts")
        timestamp = now()
        with self.database.connect() as connection:
            connection.execute("BEGIN IMMEDIATE")
            result = connection.execute(
                "UPDATE jobs SET scene_plan=?, stage='scene_plan', updated_at=? WHERE id=? AND status IN ('queued', 'awaiting_review', 'failed', 'cancelled')",
                (scene_plan, timestamp, str(job_id)),
            )
            if not result.rowcount:
                connection.execute("ROLLBACK")
                return None
            self._record_version(connection, job_id, timestamp)
            attempt = connection.execute("SELECT attempt FROM jobs WHERE id = ?", (str(job_id),)).fetchone()["attempt"]
            connection.execute("INSERT INTO job_events (job_id, actor, kind, comment, attempt, created_at) VALUES (?, ?, 'scene_plan_updated', NULL, ?, ?)", (str(job_id), actor, attempt, timestamp))
            connection.execute("COMMIT")
        return self.get_job(job_id)

    def start(self, job_id: UUID, actor: str) -> Job | None:
        """Start only an initial, planned long-form job."""
        with self.database.connect() as connection:
            connection.execute("BEGIN IMMEDIATE")
            current = connection.execute("SELECT format, scene_plan, status FROM jobs WHERE id = ?", (str(job_id),)).fetchone()
            if not current or current["format"] != "long" or not current["scene_plan"] or current["status"] != "queued":
                connection.execute("ROLLBACK")
                return None
            self._transition(connection, job_id, actor=actor, kind="started", status="queued", stage="render")
            connection.execute("COMMIT")
        return self.get_job(job_id)

    def review(self, job_id: UUID, actor: str, action: str, comment: str | None) -> Job | None:
        job = self.get_job(job_id)
        if not job:
            return None
        if action in {"deny", "retry"} and not (comment and comment.strip()):
            raise ValueError(f"a comment is required to {action} a job")
        if action == "approve":
            if job.status != "awaiting_review":
                raise ValueError("only a review-ready job can be approved")
            status, stage = "approved", "complete"
        elif action == "deny":
            if job.status != "awaiting_review":
                raise ValueError("only a review-ready job can be denied")
            status, stage = "cancelled", "review"
        else:
            if job.status not in {"awaiting_review", "failed", "cancelled"}:
                raise ValueError("only a reviewed or failed job can be retried")
            status, stage = "queued", "render"
        with self.database.connect() as connection:
            connection.execute("BEGIN IMMEDIATE")
            if action == "retry":
                timestamp = now()
                current = connection.execute("SELECT attempt FROM jobs WHERE id = ?", (str(job_id),)).fetchone()
                connection.execute(
                    "INSERT INTO job_events (job_id, actor, kind, comment, attempt, created_at) VALUES (?, ?, 'retry', ?, ?, ?)",
                    (str(job_id), actor, comment, current["attempt"], timestamp),
                )
                next_attempt = current["attempt"] + 1
                connection.execute(
                    "UPDATE jobs SET attempt=?, status=?, stage=?, lease_expires_at=NULL, lease_owner=NULL, updated_at=? WHERE id=?",
                    (next_attempt, status, stage, timestamp, str(job_id)),
                )
                connection.execute("INSERT INTO job_attempts (job_id, attempt, created_at) VALUES (?, ?, ?)", (str(job_id), next_attempt, timestamp))
                self._record_version(connection, job_id, timestamp)
                connection.execute(
                    "INSERT INTO job_events (job_id, actor, kind, comment, attempt, created_at) VALUES (?, ?, 'attempt_started', NULL, ?, ?)",
                    (str(job_id), actor, next_attempt, timestamp),
                )
            else:
                self._transition(connection, job_id, actor=actor, kind=action, status=status, stage=stage, comment=comment)
            connection.execute("COMMIT")
        return self.get_job(job_id)

    def claim_next(self, actor: str, lease_seconds: int = 300, *, lease_owner: str | None = None) -> UUID | None:
        """Atomically claim one eligible job and recover only abandoned claims."""
        timestamp = now()
        expires = (datetime.now(UTC) + timedelta(seconds=max(1, lease_seconds))).isoformat()
        owner = lease_owner or actor
        with self.database.connect() as connection:
            connection.execute("BEGIN IMMEDIATE")
            expired = connection.execute("SELECT id FROM jobs WHERE status = 'generating' AND lease_expires_at IS NOT NULL AND lease_expires_at <= ?", (timestamp,)).fetchall()
            for row in expired:
                self._transition(connection, row["id"], actor=actor, kind="lease_recovered", status="queued", stage="render")
            active = connection.execute("SELECT 1 FROM jobs WHERE status = 'generating' LIMIT 1").fetchone()
            if active:
                connection.execute("COMMIT")
                return None
            row = connection.execute(
                "SELECT id FROM jobs WHERE status = 'queued' AND "
                "(format = 'short' OR (format = 'long' AND scene_plan IS NOT NULL AND stage = 'render')) "
                "ORDER BY created_at LIMIT 1"
            ).fetchone()
            if not row:
                connection.execute("COMMIT")
                return None
            self._transition(
                connection, row["id"], actor=actor, kind="claimed", status="generating", stage="render",
                lease_expires_at=expires, lease_owner=owner,
            )
            connection.execute("COMMIT")
            return UUID(row["id"])

    def renew_lease(self, job_id: UUID, lease_owner: str, lease_seconds: int = 300) -> bool:
        """Extend a generating claim only when the original worker still owns it."""
        timestamp = now()
        expires = (datetime.now(UTC) + timedelta(seconds=max(1, lease_seconds))).isoformat()
        with self.database.connect() as connection:
            result = connection.execute(
                "UPDATE jobs SET lease_expires_at=?, updated_at=? "
                "WHERE id=? AND status='generating' AND lease_owner=? AND lease_expires_at > ?",
                (expires, timestamp, str(job_id), lease_owner, timestamp),
            )
        return bool(result.rowcount)

    @staticmethod
    def _claim_is_owned(connection: sqlite3.Connection, job_id: UUID, lease_owner: str) -> bool:
        row = connection.execute(
            "SELECT 1 FROM jobs WHERE id=? AND status='generating' AND lease_owner=?",
            (str(job_id), lease_owner),
        ).fetchone()
        return row is not None

    def automatic_retry(self, job_id: UUID, actor: str, error: str, *, lease_owner: str | None = None) -> bool:
        with self.database.connect() as connection:
            connection.execute("BEGIN IMMEDIATE")
            row = connection.execute("SELECT retry_count FROM jobs WHERE id = ?", (str(job_id),)).fetchone()
            if not row or row["retry_count"] >= 1 or (lease_owner and not self._claim_is_owned(connection, job_id, lease_owner)):
                connection.execute("ROLLBACK")
                return False
            self._transition(connection, job_id, actor=actor, kind="automatic_retry", status="queued", stage="render", comment=error, retry_count=1)
            connection.execute("COMMIT")
        return True

    def interrupt(self, job_id: UUID, actor: str, *, lease_owner: str | None = None) -> bool:
        with self.database.connect() as connection:
            connection.execute("BEGIN IMMEDIATE")
            if lease_owner and not self._claim_is_owned(connection, job_id, lease_owner):
                connection.execute("ROLLBACK")
                return False
            self._transition(connection, job_id, actor=actor, kind="shutdown_interrupted", status="queued", stage="render")
            connection.execute("COMMIT")
        return True

    def fail(self, job_id: UUID, actor: str, error: str, *, lease_owner: str | None = None) -> bool:
        with self.database.connect() as connection:
            connection.execute("BEGIN IMMEDIATE")
            if lease_owner and not self._claim_is_owned(connection, job_id, lease_owner):
                connection.execute("ROLLBACK")
                return False
            self._transition(connection, job_id, actor=actor, kind="failed", status="failed", stage="failed", comment=error)
            connection.execute("COMMIT")
        return True

    def ready_for_review(self, job_id: UUID, actor: str, *, lease_owner: str | None = None) -> bool:
        with self.database.connect() as connection:
            connection.execute("BEGIN IMMEDIATE")
            if lease_owner and not self._claim_is_owned(connection, job_id, lease_owner):
                connection.execute("ROLLBACK")
                return False
            self._transition(connection, job_id, actor=actor, kind="review_ready", status="awaiting_review", stage="review")
            connection.execute("COMMIT")
        return True

    def scene_started(
        self, job_id: UUID, attempt: int, scene_index: int, prompt: str, output_name: str, *, lease_owner: str | None = None,
    ) -> bool:
        timestamp = now()
        with self.database.connect() as connection:
            connection.execute("BEGIN IMMEDIATE")
            if lease_owner and not self._claim_is_owned(connection, job_id, lease_owner):
                connection.execute("ROLLBACK")
                return False
            connection.execute("INSERT OR IGNORE INTO job_attempt_scenes VALUES (?, ?, ?, ?, ?, 'pending', ?, ?, NULL)", (str(job_id), attempt, scene_index, prompt, output_name, timestamp, timestamp))
            connection.execute("UPDATE job_attempt_scenes SET status='rendering', updated_at=? WHERE job_id=? AND attempt=? AND scene_index=?", (timestamp, str(job_id), attempt, scene_index))
            connection.execute("INSERT INTO job_events (job_id, actor, kind, comment, attempt, created_at) VALUES (?, 'worker', 'scene_started', ?, ?, ?)", (str(job_id), str(scene_index), attempt, timestamp))
            connection.execute("COMMIT")
        return True

    def completed_scene_names(self, job_id: UUID, attempt: int) -> dict[int, str]:
        with self.database.connect() as connection:
            rows = connection.execute("SELECT scene_index, output_name FROM job_attempt_scenes WHERE job_id=? AND attempt=? AND status='complete' ORDER BY scene_index", (str(job_id), attempt)).fetchall()
        return {row["scene_index"]: row["output_name"] for row in rows}

    def scene_complete(self, job_id: UUID, attempt: int, scene_index: int, *, lease_owner: str | None = None) -> bool:
        timestamp = now()
        with self.database.connect() as connection:
            connection.execute("BEGIN IMMEDIATE")
            if lease_owner and not self._claim_is_owned(connection, job_id, lease_owner):
                connection.execute("ROLLBACK")
                return False
            connection.execute("UPDATE job_attempt_scenes SET status='complete', updated_at=?, completed_at=? WHERE job_id=? AND attempt=? AND scene_index=?", (timestamp, timestamp, str(job_id), attempt, scene_index))
            connection.execute("INSERT INTO job_events (job_id, actor, kind, comment, attempt, created_at) VALUES (?, 'worker', 'scene_complete', ?, ?, ?)", (str(job_id), str(scene_index), attempt, timestamp))
            connection.execute("COMMIT")
        return True

    def record_delivery(self, job_id: UUID, visibility: str, status: str, result: str | None = None) -> None:
        timestamp = now()
        with self.database.connect() as connection:
            attempt = connection.execute("SELECT attempt FROM jobs WHERE id = ?", (str(job_id),)).fetchone()["attempt"]
            connection.execute("INSERT INTO job_deliveries (job_id, attempt, visibility, status, result, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?)", (str(job_id), attempt, visibility, status, result, timestamp, timestamp))
            connection.execute("INSERT INTO job_events (job_id, actor, kind, comment, attempt, created_at) VALUES (?, 'owner', ?, ?, ?, ?)", (str(job_id), f"delivery_{status}", result, attempt, timestamp))

    def add_asset(self, asset_id: UUID, job_id: UUID, original_name: str, content_type: str, stored_name: str) -> Asset:
        timestamp = now()
        with self.database.connect() as connection:
            connection.execute("INSERT INTO assets VALUES (?, ?, ?, ?, ?, ?)", (str(asset_id), str(job_id), original_name, content_type, stored_name, timestamp))
        return Asset(id=asset_id, job_id=job_id, original_name=original_name, content_type=content_type, stored_name=stored_name, created_at=timestamp)

    def list_assets(self, job_id: UUID | str) -> list[Asset]:
        with self.database.connect() as connection:
            rows = connection.execute("SELECT * FROM assets WHERE job_id=? ORDER BY created_at, id", (str(job_id),)).fetchall()
        return [Asset.model_validate(dict(row)) for row in rows]

    def get_asset(self, asset_id: UUID) -> Asset | None:
        with self.database.connect() as connection:
            row = connection.execute("SELECT * FROM assets WHERE id=?", (str(asset_id),)).fetchone()
        return Asset.model_validate(dict(row)) if row else None
