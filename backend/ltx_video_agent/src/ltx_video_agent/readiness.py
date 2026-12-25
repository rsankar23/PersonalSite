"""Local render prerequisite evaluation shared by diagnostics and execution."""
from __future__ import annotations

import shutil
from dataclasses import dataclass
from pathlib import Path
from typing import TYPE_CHECKING

if TYPE_CHECKING:
    from .settings import Settings


@dataclass(frozen=True)
class RenderReadiness:
    available: bool
    limitations: tuple[str, ...]
    available_disk_bytes: int


def mps_available() -> tuple[bool, str]:
    try:
        import torch  # type: ignore
    except ImportError:
        return False, "PyTorch is not installed; diagnostic does not install it"
    available = bool(torch.backends.mps.is_available())
    return available, "available" if available else "PyTorch MPS backend is unavailable"


def evaluate_render_readiness(settings: Settings) -> RenderReadiness:
    limitations: list[str] = []
    model_ready = bool(settings.model_path and settings.model_path.exists())
    runtime_ready = bool(settings.runtime_path and settings.runtime_path.is_file())
    if not model_ready:
        limitations.append("No configured local LTX model artifacts were found.")
    if not runtime_ready:
        limitations.append("No configured local LTX runtime was found.")
    if not settings.ltx_authorized:
        limitations.append("The owner has not confirmed that the configured LTX runtime and model are authorized for local use.")

    probe = settings.data_root if settings.data_root.exists() else settings.data_root.parent
    available_disk_bytes = shutil.disk_usage(probe).free
    if available_disk_bytes < settings.disk_reserve_bytes:
        limitations.append("Available disk is below the configured reserve.")

    mps, reason = mps_available()
    if not mps:
        limitations.append(reason)
    return RenderReadiness(not limitations, tuple(limitations), available_disk_bytes)
