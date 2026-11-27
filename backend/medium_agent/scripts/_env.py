"""Minimal .env loader shared by the helper scripts (no third-party dependency)."""
import os
import pathlib
import re

ROOT = pathlib.Path(__file__).resolve().parent.parent
_LINE = re.compile(r"^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*?)\s*$")


def load_env(path: pathlib.Path = ROOT / ".env") -> None:
    """Load KEY=VALUE pairs into os.environ without overriding variables already set."""
    if not path.exists():
        return
    for raw in path.read_text().splitlines():
        if not raw.strip() or raw.lstrip().startswith("#"):
            continue
        m = _LINE.match(raw)
        if not m:
            continue
        key, val = m.groups()
        if len(val) >= 2 and val[0] == val[-1] and val[0] in "\"'":
            val = val[1:-1]
        os.environ.setdefault(key, val)
