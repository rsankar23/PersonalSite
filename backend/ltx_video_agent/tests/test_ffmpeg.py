from pathlib import Path

from ltx_video_agent.ffmpeg import FfmpegAssembler


def test_assembler_uses_argument_lists_and_creates_manual_package(tmp_path: Path) -> None:
    commands: list[list[str]] = []
    scene_one = tmp_path / "scene-000.mp4"
    scene_two = tmp_path / "scene-001.mp4"
    scene_one.write_bytes(b"one")
    scene_two.write_bytes(b"two")
    output = tmp_path / "output.mp4"

    def run(arguments: list[str]):
        commands.append(arguments)
        if arguments[0] == "ffmpeg":
            output.write_bytes(b"validated video")
        return True

    assembler = FfmpegAssembler(run=run)
    assert assembler.assemble(job_id="job", scene_paths=[scene_one, scene_two], output_path=output) == output
    package = assembler.manual_package(
        job_id="job", output_path=output, scene_plan='["one", "two"]', metadata={"prompt": "test"}, media_root=tmp_path,
    )

    assert commands[0][0] == "ffmpeg"
    assert all(not isinstance(command, str) for command in commands)
    assert package == tmp_path / "job" / "attempt-0001" / "manual-publish"
    assert (package / "video.mp4").read_bytes() == b"validated video"
    assert (package / "scene-plan.json").read_text() == '["one", "two"]'
    assert (package / "metadata.json").is_file()
    assert (package / "checksums.sha256").is_file()
