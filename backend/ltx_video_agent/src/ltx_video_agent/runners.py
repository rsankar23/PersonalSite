"""Local LTX runtime adapter. It never installs or downloads model artifacts."""
from __future__ import annotations

import shutil
import subprocess
import threading
from collections.abc import Callable, Iterable
from pathlib import Path


class LtxUnavailableError(RuntimeError):
    pass


class LtxRenderError(RuntimeError):
    pass


class LtxRunner:
    def __init__(
        self,
        *,
        runtime_path: Path | None,
        model_path: Path | None,
        run: Callable[[list[str]], int] | None = None,
        validate: Callable[[Path], bool] | None = None,
        readiness: Callable[[], tuple[str, ...]] | None = None,
    ):
        self.runtime_path = runtime_path
        self.model_path = model_path
        self._run = run or self._subprocess_run
        self._validate = validate or self._validate_video
        self._readiness = readiness
        self._process_lock = threading.Lock()
        self._active_process: subprocess.Popen[str] | None = None

    def stop(self) -> None:
        """Terminate the currently running local LTX process, if any."""
        with self._process_lock:
            process = self._active_process
        if not process or process.poll() is not None:
            return
        try:
            process.terminate()
            process.wait(timeout=10)
        except ProcessLookupError:
            return
        except subprocess.TimeoutExpired:
            try:
                process.kill()
                process.wait(timeout=10)
            except ProcessLookupError:
                return

    def _subprocess_run(self, arguments: list[str]) -> int:
        process = subprocess.Popen(arguments, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        with self._process_lock:
            self._active_process = process
        try:
            process.communicate(timeout=60 * 60)
            return process.returncode
        except subprocess.TimeoutExpired as error:
            self.stop()
            raise error
        finally:
            with self._process_lock:
                if self._active_process is process:
                    self._active_process = None

    @staticmethod
    def _validate_video(path: Path) -> bool:
        ffprobe = shutil.which("ffprobe")
        if not ffprobe or not path.is_file() or path.stat().st_size == 0:
            return False
        result = subprocess.run([ffprobe, "-v", "error", "-show_entries", "format=duration", "-of", "default=nw=1", str(path)], check=False, capture_output=True, text=True, timeout=30)
        return result.returncode == 0 and result.stdout.startswith("duration=")

    def render(self, *, job_id: str, prompt: str, output_path: Path, references: Iterable[Path] = (), scene_index: int | None = None) -> Path:
        if self._readiness:
            limitations = self._readiness()
            if limitations:
                raise LtxUnavailableError("render prerequisites are unavailable: " + " ".join(limitations))
        if not self.runtime_path or not self.runtime_path.is_file() or not self.model_path or not self.model_path.exists():
            raise LtxUnavailableError("configured local LTX runtime and model artifacts are required")
        output_path.parent.mkdir(parents=True, exist_ok=True)
        arguments = [str(self.runtime_path), "--model-path", str(self.model_path), "--prompt", prompt, "--output", str(output_path)]
        for reference in references:
            arguments.extend(["--reference", str(reference)])
        if scene_index is not None:
            arguments.extend(["--scene-index", str(scene_index)])
        try:
            return_code = self._run(arguments)
        except (OSError, subprocess.TimeoutExpired) as error:
            raise LtxRenderError(f"LTX runtime could not complete: {error}") from error
        if return_code != 0 or not self._validate(output_path):
            raise LtxRenderError("LTX runtime did not produce a validated video output")
        return output_path
