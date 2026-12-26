"""Safe local FFmpeg assembly and manual-publish package creation."""
from __future__ import annotations

import hashlib
import json
import shutil
import subprocess
from collections.abc import Callable, Iterable
from pathlib import Path


class FfmpegError(RuntimeError):
    pass


class FfmpegAssembler:
    def __init__(self, *, run: Callable[[list[str]], bool] | None = None):
        self._run = run or self._subprocess_run

    @staticmethod
    def _subprocess_run(arguments: list[str]) -> bool:
        try:
            return subprocess.run(arguments, check=False, capture_output=True, text=True, timeout=60 * 30).returncode == 0
        except (OSError, subprocess.TimeoutExpired):
            return False

    @staticmethod
    def _concat_entry(path: Path) -> str:
        return "file '" + str(path.resolve()).replace("'", "'\\''") + "'\n"

    def assemble(self, *, job_id: str, scene_paths: Iterable[Path], output_path: Path) -> Path:
        scenes = list(scene_paths)
        if not scenes or any(not path.is_file() or path.stat().st_size == 0 for path in scenes):
            raise FfmpegError("validated scene outputs are required for assembly")
        ffmpeg, ffprobe = shutil.which("ffmpeg"), shutil.which("ffprobe")
        if not ffmpeg or not ffprobe:
            raise FfmpegError("ffmpeg and ffprobe are required for assembly")
        output_path.parent.mkdir(parents=True, exist_ok=True)
        manifest = output_path.parent / f".{job_id}-concat.txt"
        manifest.write_text("".join(self._concat_entry(path) for path in scenes), encoding="utf-8")
        try:
            if not self._run(["ffmpeg", "-y", "-f", "concat", "-safe", "0", "-i", str(manifest), "-c", "copy", str(output_path)]):
                raise FfmpegError("ffmpeg assembly failed")
            if not self._run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "default=nw=1", str(output_path)]):
                raise FfmpegError("ffprobe rejected assembled output")
        finally:
            manifest.unlink(missing_ok=True)
        if not output_path.is_file() or output_path.stat().st_size == 0:
            raise FfmpegError("ffmpeg did not produce an output file")
        return output_path

    def manual_package(self, *, job_id: str, attempt: int = 1, output_path: Path, scene_plan: str | None, metadata: dict[str, object], media_root: Path) -> Path:
        if not output_path.is_file() or output_path.stat().st_size == 0:
            raise FfmpegError("cannot package a missing output")
        package = media_root / str(job_id) / f"attempt-{attempt:04d}" / "manual-publish"
        package.mkdir(parents=True, exist_ok=True)
        video = package / "video.mp4"
        shutil.copy2(output_path, video)
        (package / "scene-plan.json").write_text(scene_plan or "[]", encoding="utf-8")
        (package / "metadata.json").write_text(json.dumps(metadata, indent=2, sort_keys=True), encoding="utf-8")
        checksums = []
        for path in (video, package / "scene-plan.json", package / "metadata.json"):
            checksums.append(f"{hashlib.sha256(path.read_bytes()).hexdigest()}  {path.name}")
        (package / "checksums.sha256").write_text("\n".join(checksums) + "\n", encoding="utf-8")
        return package
