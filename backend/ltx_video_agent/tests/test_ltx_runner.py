from pathlib import Path

import pytest

from ltx_video_agent.runners import LtxRunner, LtxUnavailableError


def test_runner_requires_configured_existing_runtime_and_model(tmp_path: Path) -> None:
    runner = LtxRunner(runtime_path=None, model_path=None)
    with pytest.raises(LtxUnavailableError):
        runner.render(job_id="job", prompt="prompt", output_path=tmp_path / "output.mp4")


def test_runner_invokes_configured_runtime_without_downloads(tmp_path: Path) -> None:
    runtime = tmp_path / "ltx-runtime"
    model = tmp_path / "model"
    runtime.write_text("runtime")
    model.mkdir()
    output = tmp_path / "output.mp4"
    commands: list[list[str]] = []

    def run(args: list[str]) -> int:
        commands.append(args)
        output.write_bytes(b"video")
        return 0

    runner = LtxRunner(runtime_path=runtime, model_path=model, run=run, validate=lambda path: path.read_bytes() == b"video")
    assert runner.render(job_id="job", prompt="prompt", output_path=output) == output
    assert commands == [[str(runtime), "--model-path", str(model), "--prompt", "prompt", "--output", str(output)]]


def test_runner_blocks_render_when_shared_readiness_has_limitations(tmp_path: Path) -> None:
    runtime = tmp_path / "ltx-runtime"
    model = tmp_path / "model"
    runtime.write_text("runtime")
    model.mkdir()
    runner = LtxRunner(
        runtime_path=runtime,
        model_path=model,
        readiness=lambda: ("Available disk is below the configured reserve.",),
    )

    with pytest.raises(LtxUnavailableError, match="disk"):
        runner.render(job_id="job", prompt="prompt", output_path=tmp_path / "output.mp4")
