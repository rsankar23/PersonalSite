"""Single-claim durable local production worker."""
from __future__ import annotations

import json
import sqlite3
import threading
from pathlib import Path
from uuid import UUID, uuid4

from langgraph.checkpoint.sqlite import SqliteSaver

from .ffmpeg import FfmpegAssembler, FfmpegError
from .graph import build_production_graph
from .notifiers import TelegramNotifier
from .repositories import JobRepository
from .runners import LtxRenderError, LtxRunner, LtxUnavailableError


class RetryableRenderError(RuntimeError):
    """A temporary local render or assembly failure eligible for one retry."""


class WorkerStopping(RuntimeError):
    """Shutdown interrupted active local work after its subprocess was stopped."""


class VideoWorker:
    def __init__(
        self, repository: JobRepository, media_root: Path, runner: LtxRunner, assembler: FfmpegAssembler,
        notifier: TelegramNotifier, workspace_url: str, *, lease_seconds: int = 300,
    ):
        self.repository = repository
        self.media_root = media_root.resolve()
        self.runner = runner
        self.assembler = assembler
        self.notifier = notifier
        self.workspace_url = workspace_url.rstrip("/")
        self.lease_seconds = lease_seconds
        self._checkpoint_connection = sqlite3.connect(repository.database.path, check_same_thread=False)
        self._checkpointer = SqliteSaver(self._checkpoint_connection)
        self._stop_requested = threading.Event()

    @property
    def stop_requested(self) -> bool:
        return self._stop_requested.is_set()

    def request_stop(self) -> None:
        """Stop a live LTX subprocess before the checkpointer is closed."""
        self._stop_requested.set()
        stop = getattr(self.runner, "stop", None)
        if callable(stop):
            stop()

    def close(self) -> None:
        self._checkpoint_connection.close()

    def _ensure_running(self, lease_lost: threading.Event | None = None) -> None:
        if self.stop_requested:
            raise WorkerStopping("worker shutdown requested")
        if lease_lost and lease_lost.is_set():
            raise WorkerStopping("worker claim lease was lost")

    def _scene_plan(self, job_id: UUID, raw: str | None, prompt: str, format: str) -> list[str]:
        if format == "short":
            return [prompt]
        try:
            scenes = json.loads(raw or "")
        except json.JSONDecodeError as error:
            raise ValueError("persisted scene plan is invalid") from error
        if not isinstance(scenes, list) or not scenes or not all(isinstance(scene, str) and scene.strip() for scene in scenes):
            raise ValueError("persisted scene plan is invalid")
        return scenes

    def _references(self, job_id: UUID) -> list[Path]:
        references: list[Path] = []
        for asset in self.repository.list_assets(job_id):
            path = (self.media_root / str(job_id) / asset.stored_name).resolve()
            if not path.is_relative_to(self.media_root) or not path.is_file():
                raise LtxUnavailableError("stored reference media is unavailable or outside the configured media root")
            references.append(path)
        return references

    def _process(self, job_id: UUID, lease_owner: str, lease_lost: threading.Event) -> None:
        self._ensure_running(lease_lost)
        job = self.repository.get_job(job_id)
        if not job:
            return
        scenes = self._scene_plan(job_id, job.scene_plan, job.prompt, job.format)
        references = self._references(job.id)
        job_dir = (self.media_root / str(job.id) / f"attempt-{job.attempt:04d}").resolve()
        if not job_dir.is_relative_to(self.media_root):
            raise LtxUnavailableError("invalid job media location")
        output = job_dir / "output.mp4"

        def prepare(state: dict[str, object]) -> dict[str, object]:
            self._ensure_running(lease_lost)
            job_dir.mkdir(parents=True, exist_ok=True)
            return state

        def render(state: dict[str, object]) -> dict[str, object]:
            self._ensure_running(lease_lost)
            index = int(state.get("scene_index", 0))
            scene_output = job_dir / f"scene-{index:03d}.mp4"
            completed = self.repository.completed_scene_names(job.id, job.attempt)
            if completed.get(index) == scene_output.name and scene_output.is_file() and scene_output.stat().st_size:
                return state
            if not self.repository.scene_started(
                job.id, job.attempt, index, scenes[index], scene_output.name, lease_owner=lease_owner,
            ):
                raise WorkerStopping("worker claim lease was lost")
            try:
                self.runner.render(
                    job_id=str(job.id), prompt=scenes[index], output_path=scene_output,
                    references=references, scene_index=index,
                )
            except LtxRenderError as error:
                if self.stop_requested:
                    raise WorkerStopping("LTX rendering stopped during shutdown") from error
                raise RetryableRenderError(str(error)) from error
            self._ensure_running(lease_lost)
            if not self.repository.scene_complete(job.id, job.attempt, index, lease_owner=lease_owner):
                raise WorkerStopping("worker claim lease was lost")
            return state

        def assemble(state: dict[str, object]) -> dict[str, object]:
            self._ensure_running(lease_lost)
            scene_paths = [job_dir / f"scene-{index:03d}.mp4" for index in range(len(scenes))]
            try:
                self.assembler.assemble(job_id=str(job.id), scene_paths=scene_paths, output_path=output)
            except FfmpegError as error:
                if self.stop_requested:
                    raise WorkerStopping("assembly stopped during shutdown") from error
                raise RetryableRenderError(str(error)) from error
            self._ensure_running(lease_lost)
            self.assembler.manual_package(
                job_id=str(job.id), attempt=job.attempt, output_path=output, scene_plan=job.scene_plan,
                metadata={"job_id": str(job.id), "attempt": job.attempt, "prompt": job.prompt, "format": job.format}, media_root=self.media_root,
            )
            return state

        def review(state: dict[str, object]) -> dict[str, object]:
            self._ensure_running(lease_lost)
            if not self.repository.ready_for_review(job.id, "worker", lease_owner=lease_owner):
                raise WorkerStopping("worker claim lease was lost")
            review_url = f"{self.workspace_url}/workspace/youtube?job={job.id}"
            try:
                sent = self.notifier.notify_review(job_id=str(job.id), review_url=review_url)
                self.repository.append_event(job.id, "worker", "review_notification_sent" if sent else "review_notification_disabled")
            except Exception as error:  # notification never reverses completed local work
                self.repository.append_event(job.id, "worker", "review_notification_failed", str(error))
            return state

        graph = build_production_graph(prepare=prepare, render=render, assemble=assemble, review=review, checkpointer=self._checkpointer)
        graph.invoke(
            {"format": job.format, "scene_count": len(scenes), "scene_index": 0},
            config={"configurable": {"thread_id": f"{job.id}:{job.attempt}"}},
        )

    def _renew_lease(self, job_id: UUID, lease_owner: str, stopped: threading.Event, lost: threading.Event) -> None:
        """Keep the active claim alive while synchronous local tools are running."""
        interval = max(0.1, max(1, self.lease_seconds) / 3)
        while not stopped.wait(interval):
            if self.repository.renew_lease(job_id, lease_owner, self.lease_seconds):
                continue
            lost.set()
            stop = getattr(self.runner, "stop", None)
            if callable(stop):
                stop()
            return

    def run_once(self) -> UUID | None:
        if self.stop_requested:
            return None
        lease_owner = f"worker:{uuid4()}"
        job_id = self.repository.claim_next("worker", self.lease_seconds, lease_owner=lease_owner)
        if not job_id:
            return None
        heartbeat_stopped = threading.Event()
        lease_lost = threading.Event()
        heartbeat = threading.Thread(
            target=self._renew_lease, args=(job_id, lease_owner, heartbeat_stopped, lease_lost), daemon=True,
        )
        heartbeat.start()
        try:
            self._process(job_id, lease_owner, lease_lost)
        except WorkerStopping:
            self.repository.interrupt(job_id, "worker", lease_owner=lease_owner)
        except RetryableRenderError as error:
            if not self.repository.automatic_retry(job_id, "worker", str(error), lease_owner=lease_owner):
                self.repository.fail(job_id, "worker", str(error), lease_owner=lease_owner)
        except LtxUnavailableError as error:
            self.repository.fail(job_id, "worker", str(error), lease_owner=lease_owner)
        except Exception as error:
            self.repository.fail(job_id, "worker", f"unexpected worker failure: {error}", lease_owner=lease_owner)
        finally:
            heartbeat_stopped.set()
            heartbeat.join()
        return job_id
