from pathlib import Path

import pytest

from ltx_video_agent.database import Database
from ltx_video_agent.repositories import JobRepository


def repository(tmp_path: Path) -> JobRepository:
    db = Database(tmp_path / "state.sqlite3")
    db.initialize()
    return JobRepository(db)


def test_events_are_append_only_and_history_is_persisted(tmp_path: Path) -> None:
    store = repository(tmp_path)
    job = store.create_job("owner@example.com", "A test prompt", "short")
    store.append_event(job.id, "owner@example.com", "reviewed", "Looks good")
    assert [event.kind for event in store.list_events(job.id)] == ["created", "reviewed"]
    with pytest.raises(ValueError):
        store.update_event(1, "changed")


def test_claim_allows_only_one_active_job_atomically(tmp_path: Path) -> None:
    store = repository(tmp_path)
    first = store.create_job("owner@example.com", "first", "short")
    second = store.create_job("owner@example.com", "second", "long")
    assert store.claim_next("worker") == first.id
    assert store.claim_next("worker") is None
    assert store.get_job(second.id).status == "queued"
