"""Channel registry. A channel is a place a publication is distributed to (site, Medium, LinkedIn, ...).

Hooks are callables or "module:attr" strings resolved lazily, so this module never imports medium, linkedin,
drafting or llm (avoids the medium -> drafting -> store import cycle). Adding a channel is one register() call.
"""
import importlib
import re
from dataclasses import dataclass
from typing import Any, Optional

NAME_RE = re.compile(r"^[a-z][a-z0-9_]{0,31}$")


@dataclass(frozen=True)
class Channel:
    name: str                       # key in publication["channels"]
    label: str                      # display name, e.g. "Medium"
    position: int = 100             # display order
    linkable: bool = False          # may be the target of another channel's link_channel
    public: bool = True             # appears in public channel output
    validate_url: Any = None        # (url, body) -> str ; raises ApiError
    guide: Any = None               # (pub, site_url) -> dict
    share: Any = None               # (pub, site_url, body, state) -> channel record
    reconcile: Any = None           # (pub, body) -> channel record ; settles an unknown share outcome
    legacy_sync: Any = None         # (draft_state, record) -> None ; mutates draft state


REGISTRY: dict = {}
_resolved: dict = {}


def register(ch: Channel) -> Channel:
    if not NAME_RE.fullmatch(ch.name or ""):
        raise ValueError(f"Invalid channel name: {ch.name!r}")
    REGISTRY[ch.name] = ch
    for k in [k for k in _resolved if k[0] == ch.name]:
        del _resolved[k]
    return ch


def all_channels() -> list:
    return sorted(REGISTRY.values(), key=lambda c: (c.position, c.name))


def get(name: str) -> Optional[Channel]:
    return REGISTRY.get(name)


def hook(channel: Channel, name: str):
    """Return the callable for a hook field, or None when unset."""
    ref = getattr(channel, name)
    if ref is None or callable(ref):
        return ref
    key = (channel.name, name)
    if key not in _resolved:
        module, _, attr = ref.partition(":")
        _resolved[key] = getattr(importlib.import_module(module), attr)
    return _resolved[key]


register(Channel("site", "Site", position=0, linkable=True))
register(Channel("medium", "Medium", position=10, linkable=True,
                 validate_url="medium_agent.medium:validate_url", guide="medium_agent.medium:import_guide",
                 legacy_sync="medium_agent.medium:sync_draft"))
register(Channel("linkedin", "LinkedIn", position=20,
                 share="medium_agent.linkedin:share_publication",
                 reconcile="medium_agent.linkedin:reconcile", legacy_sync="medium_agent.linkedin:sync_draft"))
