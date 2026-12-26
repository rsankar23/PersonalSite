from pathlib import Path
import threading
import time

from ltx_video_agent.database import Database
from ltx_video_agent.repositories import JobRepository
from ltx_video_agent.runners import LtxRenderError
from ltx_video_agent.worker import RetryableRenderError, VideoWorker


class FakeRunner:
    def __init__(self, failures: int = 0):
        self.failures = failures
        self.calls: list[str] = []
        self.references: list[list[Path]] = []

    def render(self, *, job_id, prompt, output_path, references=(), scene_index=None):
        self.calls.append(str(job_id))
        self.references.append(list(references))
        if len(self.calls) <= self.failures:
            raise RetryableRenderError("temporary local runtime failure")
        output_path.write_bytes(b"video")
        return output_path


class FakeAssembler:
    def __init__(self):
        self.scene_batches: list[list[Path]] = []

    def assemble(self, *, job_id, scene_paths, output_path):
        self.scene_batches.append(list(scene_paths))
        output_path.write_bytes(b"assembled")
        return output_path

    def manual_package(self, *, job_id, attempt=1, output_path, scene_plan, metadata, media_root):
        package = media_root / str(job_id) / f"attempt-{attempt:04d}" / "manual-publish"
        package.mkdir(parents=True, exist_ok=True)
        (package / "video.mp4").write_bytes(output_path.read_bytes())
        return package


class FakeNotifier:
    def __init__(self):
        self.links: list[str] = []

    def notify_review(self, *, job_id, review_url):
        self.links.append(review_url)


def store(tmp_path: Path) -> JobRepository:
    database = Database(tmp_path / "state.sqlite3")
    database.initialize()
    return JobRepository(database)


def test_short_job_generates_one_clip_then_review(tmp_path: Path) -> None:
    repository = store(tmp_path)
    job = repository.create_job("owner@example.com", "short prompt", "short")
    runner, assembler, notifier = FakeRunner(), FakeAssembler(), FakeNotifier()
    worker = VideoWorker(repository, tmp_path / "media", runner, assembler, notifier, "https://workspace.example")

    assert worker.run_once() == job.id
    result = repository.get_job(job.id)
    assert result.status == "awaiting_review"
    assert result.stage == "review"
    assert len(runner.calls) == 1
    assert len(assembler.scene_batches) == 1
    assert notifier.links == [f"https://workspace.example/workspace/youtube?job={job.id}"]


def test_long_job_requires_plan_then_renders_serial_scenes(tmp_path: Path) -> None:
    repository = store(tmp_path)
    job = repository.create_job("owner@example.com", "long prompt", "long")
    runner, assembler = FakeRunner(), FakeAssembler()
    worker = VideoWorker(repository, tmp_path / "media", runner, assembler, FakeNotifier(), "https://workspace.example")

    assert worker.run_once() is None
    repository.update_scene_plan(job.id, "owner@example.com", '["opening", "middle", "ending"]')
    assert worker.run_once() is None
    assert runner.calls == []
    repository.start(job.id, "owner@example.com")
    assert worker.run_once() == job.id
    assert runner.calls == [str(job.id)] * 3
    assert [path.name for path in assembler.scene_batches[0]] == ["scene-000.mp4", "scene-001.mp4", "scene-002.mp4"]


def test_restart_recovers_expired_lease_and_exactly_one_automatic_retry(tmp_path: Path) -> None:
    repository = store(tmp_path)
    job = repository.create_job("owner@example.com", "prompt", "short")
    runner = FakeRunner(failures=1)
    worker = VideoWorker(repository, tmp_path / "media", runner, FakeAssembler(), FakeNotifier(), "https://workspace.example", lease_seconds=0)

    assert worker.run_once() == job.id
    assert repository.get_job(job.id).status == "queued"
    assert repository.get_job(job.id).retry_count == 1
    assert worker.run_once() == job.id
    assert repository.get_job(job.id).status == "awaiting_review"
    assert "automatic_retry" in [event.kind for event in repository.list_events(job.id)]


def test_second_retryable_failure_is_terminal_until_commented_manual_retry(tmp_path: Path) -> None:
    repository = store(tmp_path)
    job = repository.create_job("owner@example.com", "prompt", "short")
    worker = VideoWorker(repository, tmp_path / "media", FakeRunner(failures=2), FakeAssembler(), FakeNotifier(), "https://workspace.example")

    worker.run_once()
    worker.run_once()
    assert repository.get_job(job.id).status == "failed"
    try:
        repository.review(job.id, "owner@example.com", "retry", None)
    except ValueError as error:
        assert "comment" in str(error)
    else:
        raise AssertionError("manual retry comment was accepted")
    result = repository.review(job.id, "owner@example.com", "retry", "Please use a warmer tone")
    assert result.status == "queued"
    assert result.retry_count == 1


def test_worker_passes_owned_reference_media_to_renderer(tmp_path: Path) -> None:
    repository = store(tmp_path)
    job = repository.create_job("owner@example.com", "prompt with reference", "short")
    media_root = tmp_path / "media"
    reference = media_root / str(job.id) / "reference.png"
    reference.parent.mkdir(parents=True)
    reference.write_bytes(b"image")
    from uuid import uuid4

    repository.add_asset(uuid4(), job.id, "reference.png", "image/png", reference.name)
    runner = FakeRunner()
    worker = VideoWorker(repository, media_root, runner, FakeAssembler(), FakeNotifier(), "https://workspace.example")

    assert worker.run_once() == job.id
    assert runner.references == [[reference.resolve()]]


def test_review_retry_renders_a_new_immutable_attempt(tmp_path: Path) -> None:
    repository = store(tmp_path)
    job = repository.create_job("owner@example.com", "prompt", "short")
    media_root = tmp_path / "media"
    runner = FakeRunner()
    worker = VideoWorker(repository, media_root, runner, FakeAssembler(), FakeNotifier(), "https://workspace.example")

    assert worker.run_once() == job.id
    first_package = media_root / str(job.id) / "attempt-0001" / "manual-publish" / "video.mp4"
    assert first_package.read_bytes() == b"assembled"
    retried = repository.review(job.id, "owner@example.com", "retry", "Render a different take.")
    assert retried and retried.attempt == 2

    assert worker.run_once() == job.id
    second_package = media_root / str(job.id) / "attempt-0002" / "manual-publish" / "video.mp4"
    assert len(runner.calls) == 2
    assert first_package.read_bytes() == b"assembled"
    assert second_package.read_bytes() == b"assembled"
    events = repository.list_events(job.id)
    assert [(event.kind, event.attempt) for event in events if event.kind in {"retry", "attempt_started"}] == [
        ("retry", 1), ("attempt_started", 2),
    ]


class LeaseBlockingRunner:
    def __init__(self) -> None:
        self.started = threading.Event()
        self.release = threading.Event()

    def render(self, *, output_path, **_):
        self.started.set()
        assert self.release.wait(timeout=5)
        output_path.write_bytes(b"video")
        return output_path


def test_active_worker_renews_lease_past_expiry(tmp_path: Path) -> None:
    repository = store(tmp_path)
    job = repository.create_job("owner@example.com", "prompt", "short")
    runner = LeaseBlockingRunner()
    worker = VideoWorker(
        repository, tmp_path / "media", runner, FakeAssembler(), FakeNotifier(), "https://workspace.example", lease_seconds=1,
    )
    thread = threading.Thread(target=worker.run_once)
    thread.start()
    assert runner.started.wait(timeout=5)

    time.sleep(1.2)
    assert repository.claim_next("second-worker", lease_seconds=1, lease_owner="second") is None

    runner.release.set()
    thread.join(timeout=5)
    assert not thread.is_alive()
    assert repository.get_job(job.id).status == "awaiting_review"
    worker.close()


class BlockingRunner:
    def __init__(self) -> None:
        self.started = threading.Event()
        self.stopped = threading.Event()

    def render(self, **_):
        self.started.set()
        assert self.stopped.wait(timeout=5)
        raise LtxRenderError("render terminated for shutdown")

    def stop(self) -> None:
        self.stopped.set()


def test_shutdown_interrupts_active_render_then_a_new_worker_recovers(tmp_path: Path) -> None:
    repository = store(tmp_path)
    job = repository.create_job("owner@example.com", "prompt", "short")
    blocking = BlockingRunner()
    worker = VideoWorker(repository, tmp_path / "media", blocking, FakeAssembler(), FakeNotifier(), "https://workspace.example")
    thread = threading.Thread(target=worker.run_once)
    thread.start()
    assert blocking.started.wait(timeout=5)

    worker.request_stop()
    thread.join(timeout=5)
    assert not thread.is_alive()
    assert repository.get_job(job.id).status == "queued"
    assert "shutdown_interrupted" in [event.kind for event in repository.list_events(job.id)]
    worker.close()

    recovery_runner = FakeRunner()
    recovery = VideoWorker(repository, tmp_path / "media", recovery_runner, FakeAssembler(), FakeNotifier(), "https://workspace.example")
    assert recovery.run_once() == job.id
    assert recovery_runner.calls == [str(job.id)]
    assert repository.get_job(job.id).status == "awaiting_review"
    recovery.close()


def test_app_shutdown_waits_for_active_render_before_closing_worker(tmp_path: Path, monkeypatch) -> None:
    from fastapi.testclient import TestClient

    from ltx_video_agent.app import create_app
    from ltx_video_agent.settings import Settings

    monkeypatch.setattr("ltx_video_agent.app.AccessVerifier", lambda _: object())
    app = create_app(Settings(
        allowed_origin="https://workspace.example",
        access_audience="audience",
        access_email="owner@example.com",
        access_jwks_json='{"keys": []}',
        data_root=tmp_path,
    ))
    worker = app.state.worker
    blocking = BlockingRunner()
    worker.runner = blocking
    job = worker.repository.create_job("owner@example.com", "prompt", "short")

    with TestClient(app):
        assert blocking.started.wait(timeout=5)
    assert blocking.stopped.is_set()
    assert worker.stop_requested
    assert worker.repository.get_job(job.id).status == "queued"
