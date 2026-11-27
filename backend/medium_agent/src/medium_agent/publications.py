"""Publications: an approved draft copied into immutable, publication-owned storage, plus per-channel state.

Storage:
  publications/_index.json                  summary entries, newest first (derived; rebuilt when missing)
  publications/{slug}.json                  the publication record
  publications/{slug}/images/{id}.{ext}     copied image bytes
Only `channels` ever changes after publish (update_channel).
"""
import hashlib
import re
from datetime import datetime, timezone

import markdown as md

from . import channels, drafting, sanitize, store
from .errors import ApiError

SLUG_RE = re.compile(r"^[a-z0-9]+(?:-[a-z0-9]+)*-[0-9a-f]{8}$")
IMAGE_ID_RE = re.compile(r"^[0-9a-f]{16}$")
_NAME_RE = re.compile(r"^[A-Za-z0-9_\-]+$")
_RECORD_KEY_RE = re.compile(r"^publications/([a-z0-9-]+)\.json$")
INDEX_KEY = "publications/_index.json"
ELIGIBLE = ("approved", "published_medium", "shared_linkedin")
MAX_IMAGE_BYTES = 4_000_000
MD_EXT = dict(extensions=["fenced_code", "tables", "sane_lists"],
              extension_configs={"tables": {"use_align_attribute": True}})


def _now() -> str:
    return datetime.now(timezone.utc).isoformat()


def valid_slug(slug) -> bool:
    return isinstance(slug, str) and len(slug) <= 80 and bool(SLUG_RE.fullmatch(slug))


def record_key(slug: str) -> str: return f"publications/{slug}.json"


def slugify(title: str, draft_id: str) -> str:
    part = re.sub(r"[^a-z0-9]+", "-", title.lower()).strip("-")[:60].strip("-") or "article"
    slug = f"{part}-{draft_id[-8:]}"
    if not valid_slug(slug):
        raise RuntimeError("bad slug")
    return slug


def site_url(pub: dict, base_url: str) -> str:
    return f"{base_url}/p/{pub['slug']}"


def base_of(pub: dict, page_url: str) -> str:
    """Inverse of site_url: the base URL a page URL was built from."""
    suffix = f"/p/{pub['slug']}"
    return page_url[:-len(suffix)] if page_url.endswith(suffix) else page_url


# ---------- storage ----------
def load(slug):
    """The publication record, or None for a malformed slug, missing/corrupt record or slug mismatch."""
    if not valid_slug(slug):
        return None
    try:
        pub = store.get_json(record_key(slug))
    except ValueError:
        return None
    return pub if isinstance(pub, dict) and pub.get("slug") == slug else None


def _hero(pub: dict):
    return next((i for i in pub.get("images", []) if i.get("hero")), None)


def _entry(pub: dict) -> dict:
    hero = _hero(pub)
    return {"slug": pub["slug"], "draft_id": pub.get("draft_id"), "title": pub["title"], "subtitle": pub["subtitle"],
            "tags": pub["tags"], "published_at": pub["published_at"], "hero_id": hero["id"] if hero else None,
            "hero_alt": hero["alt"] if hero else "", "channels": pub["channels"]}


def _valid_entry(e) -> bool:
    return (isinstance(e, dict) and valid_slug(e.get("slug")) and isinstance(e.get("title"), str)
            and isinstance(e.get("subtitle"), str) and isinstance(e.get("tags"), list)
            and isinstance(e.get("published_at"), str) and isinstance(e.get("channels"), dict))


def _read_index() -> list:
    """The only reader of the index. Missing, unparseable, non-list or holding a malformed entry:
    rebuild from record keys and write back."""
    try:
        idx = store.get_json(INDEX_KEY)
    except ValueError:
        idx = None
    if isinstance(idx, list) and all(_valid_entry(e) for e in idx):
        return idx
    print("publications index missing, unreadable or malformed; rebuilding")
    found = []
    for k in store.list_keys("publications/"):
        m = _RECORD_KEY_RE.fullmatch(k)
        pub = load(m.group(1)) if m else None
        try:
            entry = _entry(pub) if pub else None
        except (KeyError, TypeError):
            entry = None
        if _valid_entry(entry):
            found.append(entry)
    found.sort(key=lambda e: e["published_at"], reverse=True)
    store.put_json(INDEX_KEY, found)
    return found


def index_upsert(pub: dict) -> None:
    idx = [e for e in _read_index() if e.get("slug") != pub["slug"]]
    idx.append(_entry(pub))
    idx.sort(key=lambda e: str(e.get("published_at")), reverse=True)
    store.put_json(INDEX_KEY, idx)


def save(pub: dict) -> None:
    store.put_json(record_key(pub["slug"]), pub)
    index_upsert(pub)


def update_channel(slug: str, channel: str, record: dict) -> dict:
    """Replace one channel record on the stored publication and return the reloaded publication."""
    pub = load(slug)
    if pub is None:
        raise ApiError(404, "Publication not found.")
    pub["channels"][channel] = record
    save(pub)
    return load(slug)


# ---------- publish ----------
def _s(v, n: int) -> str:
    return v.strip()[:n] if isinstance(v, str) else ""


def _image_type(data: bytes):
    if data.startswith(b"\x89PNG\r\n\x1a\n"):
        return "image/png", "png"
    if data.startswith(b"\xff\xd8\xff"):
        return "image/jpeg", "jpg"
    if data[:4] == b"RIFF" and data[8:12] == b"WEBP":
        return "image/webp", "webp"
    return None


def _strip_subtitle(text: str, subtitle: str) -> str:
    lines = text.split("\n")
    i = next((n for n, l in enumerate(lines) if l.strip()), None)
    if i is None or not subtitle:
        return text
    first = lines[i].strip()
    if len(first) >= 3 and first[0] == first[-1] and first[0] in "*_":
        first = first[1:-1].strip()
    if first != subtitle:
        return text
    rest = lines[i + 1:]
    while rest and not rest[0].strip():
        rest.pop(0)
    return "\n".join(lines[:i] + rest)


def _repair_pointer(state: dict, pub: dict) -> None:
    pointer = {"slug": pub["slug"], "published_at": pub["published_at"]}
    state["publication"] = pointer
    cur = drafting.get_state(state["id"])
    if cur and cur.get("status") not in drafting.BUSY:
        cur["publication"] = pointer
        drafting.save_state(cur)


def find_for_draft(state: dict):
    """The publication already made for this draft, or None. Tries the draft's pointer, then the index by
    draft_id; a record must name this draft to be accepted, and a lost pointer is repaired."""
    ptr = state.get("publication")
    if isinstance(ptr, dict):
        pub = load(ptr.get("slug"))
        if pub and pub.get("draft_id") == state["id"]:
            return pub
    entry = next((e for e in _read_index() if e.get("draft_id") == state["id"]), None)
    pub = load(entry["slug"]) if entry else None
    if pub and pub.get("draft_id") == state["id"]:
        try:
            _repair_pointer(state, pub)
        except Exception as e:   # the record is authoritative; the pointer is only a shortcut
            print(f"could not repair publication pointer for draft {state['id']}: {type(e).__name__}")
        return pub
    return None


def publish(state: dict):
    """Publish an approved draft to the site channel. Returns (publication, created). Idempotent."""
    pub = find_for_draft(state)
    if pub:
        return pub, False
    version = state.get("approved_version")
    if state.get("status") not in ELIGIBLE or isinstance(version, bool) or not isinstance(version, int):
        raise ApiError(409, f"Draft must be approved before publishing (status: {state.get('status')}).")
    article = store.get_text(drafting.version_key(state["id"], version, "article.md"))
    meta = store.get_json(drafting.version_key(state["id"], version, "meta.json"))
    if not isinstance(meta, dict):
        raise RuntimeError("meta.json is not an object")

    title = _s(meta.get("title"), 200) or "Untitled"
    subtitle = _s(meta.get("subtitle"), 300)
    seo = _s(meta.get("seo_description"), 300) or subtitle
    raw_tags = meta.get("tags")
    tags = [t.strip()[:50] for t in raw_tags if isinstance(t, str) and t.strip()][:5] if isinstance(raw_tags, list) else []
    raw_imgs = meta.get("images")
    drafts_imgs = [i for i in raw_imgs if isinstance(i, dict)] if isinstance(raw_imgs, list) else []

    slug = slugify(title, state["id"])
    rec = load(slug)   # a retry after a partial failure: keep the record, repair the index and the pointer
    if rec:
        index_upsert(rec)
        _repair_pointer(state, rec)
        return rec, True

    images, alias, seen = [], {}, {}
    for i in drafts_imgs:
        name, key = _s(i.get("id"), 64), i.get("key")
        if not _NAME_RE.fullmatch(name) or not isinstance(key, str):
            continue
        try:
            data = store.get_bytes(key)
        except Exception as e:
            print(f"publish: image {name} skipped (read failed: {type(e).__name__})")
            continue
        kind = _image_type(data) if data else None
        if not data or len(data) > MAX_IMAGE_BYTES or not kind:
            print(f"publish: image {name} skipped (empty, oversized or unknown format)")
            continue
        iid = hashlib.sha256(data).hexdigest()[:16]
        if iid in seen:
            alias[name] = seen[iid]
            continue
        seen[iid] = name
        ikey = f"publications/{slug}/images/{iid}.{kind[1]}"
        store.put_bytes(ikey, data, kind[0])
        images.append({"id": iid, "name": name, "alt": _s(i.get("alt"), 300), "caption": _s(i.get("caption"), 300),
                       "hero": False, "content_type": kind[0], "bytes": len(data), "key": ikey})
    hero = next((i for i in images if i["name"] == "hero"), images[0] if images else None)
    if hero:
        hero["hero"] = True
    names = {i["name"] for i in images}

    def remap(m):
        n = alias.get(m.group(1), m.group(1))
        return "\n\n{{image:%s}}\n\n" % n if n in names else "\n\n"
    body = _strip_subtitle(drafting.PLACEHOLDER_RE.sub(remap, article), subtitle)

    chan = {"site": {"status": "published", "url": None},
            "medium": {"status": "pending", "url": None},
            "linkedin": {"status": "pending", "url": None}}
    m = state.get("medium") if isinstance(state.get("medium"), dict) else {}
    if m.get("url"):
        ps = m.get("publish_status")
        chan["medium"] = {"status": "published" if ps in (None, "public") else "draft", "url": m["url"],
                          "publish_status": ps or "public", "mode": m.get("mode", "manual")}
    l = state.get("linkedin") if isinstance(state.get("linkedin"), dict) else {}
    if l.get("post_urn") or state.get("linkedin_posted"):
        chan["linkedin"] = {"status": "published", "url": l.get("url"), "post_urn": l.get("post_urn"),
                            "shared_at": l.get("shared_at")}
    pub = {"slug": slug, "draft_id": state["id"], "version": version, "title": title, "subtitle": subtitle,
           "seo_description": seo, "tags": tags, "published_at": _now(), "markdown": body.strip() + "\n",
           "images": images, "channels": chan}
    save(pub)
    _repair_pointer(state, pub)
    return pub, True


# ---------- rendering ----------
def _clean_text(v: str) -> str:
    return re.sub(r"[\[\]()*\n\r]", " ", v or "")


def public_markdown(pub: dict, base_url: str, drop_hero: bool = False, hero_first: bool = False) -> str:
    """The body with absolute image URLs, safe for any renderer (raw HTML and non-http(s) links removed).
    drop_hero omits the hero from the body (the site page shows it in its header); hero_first also puts it on top."""
    imgs = {i["name"]: i for i in pub.get("images", [])}

    def block(i):
        cap = f"\n*{_clean_text(i['caption'])}*" if i.get("caption") else ""
        return f"\n\n![{_clean_text(i['alt'])}]({base_url}/p/{pub['slug']}/images/{i['id']}){cap}\n\n"

    def sub(m):
        i = imgs.get(m.group(1))
        if not i or ((drop_hero or hero_first) and i.get("hero")):
            return "\n\n"
        return block(i)
    body = drafting.PLACEHOLDER_RE.sub(sub, pub["markdown"])
    hero = _hero(pub) if hero_first else None
    if hero:
        body = block(hero) + body
    return sanitize.clean_markdown(body).strip() + "\n"


def body_html(md_text: str) -> str:
    return sanitize.clean(md.markdown(md_text, **MD_EXT))


# ---------- views (explicit allow-lists; never dict(pub)) ----------
def _channel_records(raw: dict, url: str, public_only: bool) -> dict:
    out = {}
    for ch in channels.all_channels():
        if public_only and not ch.public:
            continue
        rec = raw.get(ch.name) if isinstance(raw.get(ch.name), dict) else {"status": "pending", "url": None}
        out[ch.name] = (rec, ch)
    return out


def _public_channels(raw: dict, url: str) -> dict:
    out = {}
    for name, (rec, _) in _channel_records(raw, url, True).items():
        status = rec.get("status") if rec.get("status") in ("pending", "draft", "published") else "pending"
        link = url if name == "site" else (rec.get("url") if status == "published" else None)
        out[name] = {"status": status, "url": link}
    return out


def hero_view(pub: dict, base_url: str, caption: bool):
    hero = _hero(pub)
    if not hero:
        return None
    v = {"url": f"{base_url}/p/{pub['slug']}/images/{hero['id']}", "alt": hero["alt"]}
    if caption:
        v["caption"] = hero["caption"]
    return v


def list_item(src: dict, base_url: str) -> dict:
    """Public list item from an index entry or a full publication."""
    e = _entry(src) if "images" in src else src
    url = f"{base_url}/p/{e['slug']}"
    hero = ({"url": f"{url}/images/{e['hero_id']}", "alt": e.get("hero_alt", "")} if e.get("hero_id") else None)
    return {"slug": e["slug"], "title": e.get("title", ""), "subtitle": e.get("subtitle", ""),
            "published_at": e.get("published_at"), "tags": e.get("tags", []), "url": url, "hero": hero,
            "channels": _public_channels(e.get("channels") or {}, url)}


def detail(pub: dict, base_url: str) -> dict:
    out = list_item(pub, base_url)
    out["seo_description"] = pub["seo_description"]
    out["markdown"] = public_markdown(pub, base_url, drop_hero=_hero(pub) is not None)
    out["hero"] = hero_view(pub, base_url, True)
    out["images"] = [{"id": i["id"], "url": f"{base_url}/p/{pub['slug']}/images/{i['id']}", "alt": i["alt"],
                      "caption": i["caption"]} for i in pub.get("images", [])]
    return out


def list_view(base_url: str) -> list:
    """Invariant: only entries with channels.site.status == "published" are listed."""
    return [list_item(e, base_url) for e in _read_index()
            if isinstance(e.get("channels"), dict) and isinstance(e["channels"].get("site"), dict)
            and e["channels"]["site"].get("status") == "published"]


def owner_view(pub: dict, base_url: str) -> dict:
    out = detail(pub, base_url)
    url = out["url"]
    out["draft_id"] = pub.get("draft_id")
    out["version"] = pub.get("version")
    full = {name: dict(rec) for name, (rec, _) in _channel_records(pub.get("channels") or {}, url, False).items()}
    full["site"] = {**full.get("site", {"status": "published"}), "url": url}
    out["channels"] = full
    return out


# ---------- draft sync (legacy compatibility) ----------
def sync_draft(pub: dict, channel: str, record: dict) -> None:
    """Mirror a channel record onto the draft's legacy fields. Skipped when the draft is gone or being worked on."""
    state = drafting.get_state(pub["draft_id"])
    if state is None:
        return
    if state.get("status") in drafting.BUSY:
        print(f"sync_draft skipped: draft {pub['draft_id']} is {state['status']}")
        return
    ch = channels.get(channel)
    fn = channels.hook(ch, "legacy_sync") if ch else None
    if fn:
        fn(state, record)
        drafting.save_state(state)
