import json
from pathlib import Path

from ltx_video_agent.models import Event, Job


def test_shared_video_agent_contract_fixture_matches_backend_models() -> None:
    fixture_path = Path(__file__).resolve().parents[3] / "test" / "fixtures" / "video_agent_contract.json"
    fixture = json.loads(fixture_path.read_text())
    job = Job.model_validate(fixture["job"])
    event = Event.model_validate(fixture["event"])

    assert str(job.id) == fixture["job"]["id"]
    assert str(event.job_id) == fixture["job"]["id"]
    assert event.kind == "awaiting_review"
