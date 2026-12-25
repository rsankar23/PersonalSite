"""Bounded local reference-media ingestion. No media leaves this machine."""
from __future__ import annotations

import shutil
import subprocess
from dataclasses import dataclass
from pathlib import Path
from uuid import UUID, uuid4


class MediaError(ValueError):
    pass


@dataclass(frozen=True)
class StoredMedia:
    id: UUID
    original_name: str
    content_type: str
    path: Path


def _kind(content_type: str, data: bytes) -> str:
    if content_type == "image/png" and data.startswith(b"\x89PNG\r\n\x1a\n"):
        return ".png"
    if content_type == "image/jpeg" and data.startswith(b"\xff\xd8\xff"):
        return ".jpg"
    if content_type == "image/webp" and len(data) >= 12 and data[:4] == b"RIFF" and data[8:12] == b"WEBP":
        return ".webp"
    if content_type == "video/mp4" and len(data) >= 12 and data[4:8] == b"ftyp":
        return ".mp4"
    if content_type == "video/quicktime" and len(data) >= 12 and data[4:8] == b"ftyp":
        return ".mov"
    raise MediaError("reference file MIME type does not match its signature")


def _validate_video(path: Path) -> None:
    ffprobe = shutil.which("ffprobe")
    if not ffprobe:
        raise MediaError("ffprobe is required to accept video references")
    result = subprocess.run(
        [ffprobe, "-v", "error", "-show_entries", "format=duration", "-of", "default=nw=1", str(path)],
        capture_output=True,
        text=True,
        timeout=10,
        check=False,
    )
    if result.returncode or not result.stdout.startswith("duration="):
        raise MediaError("ffprobe rejected the video reference")


def ensure_disk_capacity(media_root: Path, incoming_bytes: int, disk_reserve_bytes: int) -> None:
    root = media_root.resolve()
    probe = root if root.exists() else root.parent
    if shutil.disk_usage(probe).free - incoming_bytes < disk_reserve_bytes:
        raise MediaError("insufficient disk space after reserve")


def store_reference_files(
    media_root: Path,
    job_id: str,
    files: list[tuple[str, str, bytes]],
    *,
    max_file_bytes: int = 20 * 1024 * 1024,
    max_files: int = 8,
    disk_reserve_bytes: int = 0,
) -> list[StoredMedia]:
    if len(files) > max_files:
        raise MediaError("too many reference files")
    names: set[str] = set()
    destination = (media_root / str(job_id)).resolve()
    root = media_root.resolve()
    if not destination.is_relative_to(root):
        raise MediaError("invalid job media location")
    total = sum(len(data) for _, _, data in files)
    ensure_disk_capacity(media_root, total, disk_reserve_bytes)
    stored: list[StoredMedia] = []
    destination.mkdir(parents=True, exist_ok=True)
    try:
        for original_name, content_type, data in files:
            candidate = Path(original_name)
            if not original_name or candidate.name != original_name or original_name in names:
                raise MediaError("reference filenames must be unique plain filenames")
            names.add(original_name)
            if not data or len(data) > max_file_bytes:
                raise MediaError("reference file exceeds the configured limit")
            suffix = _kind(content_type, data)
            asset_id = uuid4()
            path = destination / f"{asset_id}{suffix}"
            path.write_bytes(data)
            item = StoredMedia(asset_id, original_name, content_type, path)
            stored.append(item)
            if content_type.startswith("video/"):
                _validate_video(path)
    except Exception:
        for item in stored:
            item.path.unlink(missing_ok=True)
        raise
    return stored
