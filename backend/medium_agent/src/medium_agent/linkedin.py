"""LinkedIn: draft commentary with the model, then publish an article share via the Posts API."""
import re
from datetime import datetime, timezone

from . import channels, config, drafting, llm, net, pricing, publications, secrets, store
from .errors import ApiError

API = "https://api.linkedin.com/rest"

# Characters reserved by LinkedIn's "little text" format must be backslash-escaped, except for
# hashtags (a '#' directly followed by a word character).
_RESERVED = re.compile(r"([|{}@\[\]()<>\\*_~]|#(?!\w))")

SYSTEM = f"""You write LinkedIn post copy for {config.AUTHOR_NAME}, {config.AUTHOR_PROFILE}.
Style: a sharp first line that earns the 'see more' click, 600 to 1,100 characters, short paragraphs,
one concrete technical insight or number from the article (never invent facts), a pointed question or
takeaway at the end, 3 to 5 relevant hashtags on the last line. No emojis in bullets, no hype. Do not include
the article URL (it is attached as a link card). Return only the post text."""


def _headers(token: str) -> dict:
    return {"Authorization": f"Bearer {token}", "Linkedin-Version": config.LINKEDIN_VERSION,
            "X-Restli-Protocol-Version": "2.0.0"}


def escape(text: str) -> str:
    return _RESERVED.sub(lambda m: "\\" + m.group(1), text)


def draft_commentary(state: dict, feedback: str = "", pub: dict = None) -> str:
    p = pricing.get_profile(state["profile"])
    pricing.require_headroom(state["budget_usd"], state["spent_usd"], pricing.worst_commentary(p), "LinkedIn copy")
    if pub:   # a publication pins the article that was actually published
        meta = {"title": pub["title"], "subtitle": pub["subtitle"]}
        article = drafting.PLACEHOLDER_RE.sub("", pub["markdown"])
    else:
        version = state.get("approved_version") or state["version"]
        meta = store.get_json(drafting.version_key(state["id"], version, "meta.json"))
        article = store.get_text(drafting.version_key(state["id"], version, "article.md"))
    prior = (state.get("linkedin") or {}).get("commentary", "")
    user = f"Article title: {meta['title']}\nSubtitle: {meta.get('subtitle', '')}\n\nArticle:\n{article}\n"
    if prior and feedback:
        user += f"\nCurrent LinkedIn draft:\n{prior}\n\nAuthor feedback to apply:\n{feedback}\n"
    meter = pricing.Meter(p.rates)
    try:
        effort = "low" if p.effort == "low" else "medium"
        return llm.generate(SYSTEM, user, p.model_id, effort, p.commentary_max_tokens, meter).strip()
    finally:
        drafting.charge(state, f"linkedin copy ({p.name}: {meter.in_tokens} in / {meter.out_tokens} out tokens)", meter.usd)


def _upload_thumbnail(token: str, owner: str, image_bytes: bytes) -> str:
    status, _, res = net.request("POST", f"{API}/images?action=initializeUpload", headers=_headers(token),
                                 json_body={"initializeUploadRequest": {"owner": owner}})
    if status != 200:
        raise ApiError(502, f"LinkedIn image init failed ({status}): {res}")
    value = res["value"]
    status, _, _ = net.request("PUT", value["uploadUrl"], headers={"Authorization": f"Bearer {token}",
                               "Content-Type": "application/octet-stream"}, data=image_bytes, timeout=60)
    if status not in (200, 201):
        raise ApiError(502, f"LinkedIn image upload failed ({status}).")
    return value["image"]


def share(state: dict, commentary: str, article_url: str, article: dict = None) -> dict:
    """Post an article share. `article` ({title, description, thumbnail_key}) comes from a publication;
    without it the title, description and thumbnail are read from the draft's approved version."""
    if article is None and state.get("status") not in ("approved", "published_medium", "shared_linkedin"):
        raise ApiError(409, "Draft must be approved before sharing.")
    sec = secrets.get()
    token, owner = sec.get("linkedin_access_token"), sec.get("linkedin_person_urn")
    if not token or not owner:
        raise ApiError(412, "LinkedIn is not connected. Run scripts/linkedin_auth.py to store a token.")
    if article is None:
        meta = store.get_json(drafting.version_key(state["id"], state["approved_version"], "meta.json"))
        hero = next((i for i in meta.get("images", []) if "key" in i), None)
        article = {"title": meta["title"], "description": meta.get("subtitle") or meta.get("seo_description") or "",
                   "thumbnail_key": hero["key"] if hero else None}
    content = {"article": {"source": article_url, "title": article["title"][:200],
                           "description": article["description"][:250]}}
    if article["thumbnail_key"]:
        try:
            content["article"]["thumbnail"] = _upload_thumbnail(token, owner, store.get_bytes(article["thumbnail_key"]))
        except ApiError as e:
            print(f"thumbnail skipped: {e.message}")  # post still goes out with LinkedIn's own scrape

    body = {
        "author": owner, "commentary": escape(commentary), "visibility": "PUBLIC",
        "distribution": {"feedDistribution": "MAIN_FEED", "targetEntities": [], "thirdPartyDistributionChannels": []},
        "content": content, "lifecycleState": "PUBLISHED", "isReshareDisabledByAuthor": False,
    }
    status, headers, res = net.request("POST", f"{API}/posts", headers=_headers(token), json_body=body)
    if status == 401:
        raise ApiError(401, "LinkedIn token expired (they last about 60 days). Re-run scripts/linkedin_auth.py.")
    if status != 201:
        raise ApiError(502, f"LinkedIn post failed ({status}): {res}")
    urn = next((v for k, v in headers.items() if k.lower() == "x-restli-id"), None)
    return {"post_urn": urn, "url": f"https://www.linkedin.com/feed/update/{urn}/" if urn else None}


# ---------- channel hooks ----------
def _now() -> str:
    return datetime.now(timezone.utc).isoformat()


def _in_progress(rec: dict) -> bool:
    try:
        started = datetime.fromisoformat(rec["sharing_at"])
    except (KeyError, TypeError, ValueError):
        return False
    return rec.get("status") == "pending" and (datetime.now(timezone.utc) - started).total_seconds() < 60


def share_publication(pub: dict, site_url: str, body: dict, state: dict) -> dict:
    """Channel hook: share a publication to LinkedIn. `body` is already validated by the route layer.
    Returns the new channel record (already saved). Never writes draft state."""
    state = state or {}
    link = body.get("link_channel") or "site"
    target = channels.get(link)
    if not target or not target.linkable:
        names = ", ".join(c.name for c in channels.all_channels() if c.linkable)
        raise ApiError(400, f"link_channel must be one of: {names}.")
    current = pub["channels"].get("linkedin") or {}
    if current.get("status") == "published" or (state.get("linkedin") or {}).get("post_urn"):
        raise ApiError(409, "Already shared to LinkedIn.")
    if _in_progress(current):
        raise ApiError(409, "A LinkedIn share is already in progress.")
    if link == "site":
        url = site_url
    else:
        rec = pub["channels"].get(link) or {}
        url = rec.get("url")
        if not url or not (rec.get("status") == "published" or rec.get("publish_status") == "unlisted"):
            raise ApiError(409, f"{target.label} has no public URL yet; record it first or use link_channel=site.")
    text = body.get("commentary") or (state.get("linkedin") or {}).get("commentary")
    if not text:
        raise ApiError(400, "No commentary. Call linkedin/preview first or pass 'commentary'.")
    hero = next((i for i in pub["images"] if i.get("hero")), None)
    article = {"title": pub["title"], "description": pub["subtitle"] or pub["seo_description"],
               "thumbnail_key": hero["key"] if hero else None}
    slug = pub["slug"]
    publications.update_channel(slug, "linkedin", {"status": "pending", "url": None, "sharing_at": _now()})
    try:
        result = share(state, text, url, article=article)
    except BaseException:
        try:
            publications.update_channel(slug, "linkedin", {"status": "pending", "url": None})
        except Exception as e:
            print(f"could not clear LinkedIn sharing marker for {slug}: {type(e).__name__}")
        raise
    record = {"status": "published", "url": result["url"], "post_urn": result["post_urn"], "link_channel": link,
              "commentary": text, "shared_at": _now()}
    for attempt in (1, 2):   # the post exists now; record it, retrying once
        try:
            publications.update_channel(slug, "linkedin", record)
            break
        except Exception as e:
            if attempt == 2:
                print(f"LinkedIn post {record['post_urn']} for {slug} was created but not recorded: {type(e).__name__}")
    return record


def sync_draft(state: dict, rec: dict) -> None:
    """Channel hook: mirror a published LinkedIn record onto the legacy draft fields."""
    if rec.get("status") != "published":
        return
    state["linkedin"] = {"commentary": rec.get("commentary"), "post_urn": rec.get("post_urn"),
                         "url": rec.get("url"), "shared_at": rec.get("shared_at")}
    if state.get("status") in ("approved", "published_medium"):
        state["status"] = "shared_linkedin"
