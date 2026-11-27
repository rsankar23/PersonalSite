"""HTTP API (Lambda Function URL, payload v2). Long-running work is handed to the worker Lambda."""
import contextvars
import hmac
import json
import re
import traceback
from datetime import datetime, timezone
from urllib.parse import urlsplit

import boto3

from .. import channels, config, drafting, linkedin, medium, pricing, publications, secrets, store, topics
from ..errors import ApiError
from . import public

_lambda = None
_BASE_URL = contextvars.ContextVar("base_url", default=None)   # set per request by handler()


def _invoke_worker(payload: dict) -> None:
    global _lambda
    _lambda = _lambda or boto3.client("lambda")
    _lambda.invoke(FunctionName=config.WORKER_FUNCTION, InvocationType="Event", Payload=json.dumps(payload).encode())


def _resp(status: int, body) -> dict:
    return {"statusCode": status, "headers": {"Content-Type": "application/json"},
            "body": json.dumps(body, default=str)}


def _text(body: dict, key: str, max_len: int, required: bool = True) -> str:
    v = body.get(key)
    if v is None or v == "":
        if required:
            raise ApiError(400, f"'{key}' is required.")
        return ""
    if not isinstance(v, str) or len(v) > max_len:
        raise ApiError(400, f"'{key}' must be a string up to {max_len} characters.")
    return v.strip()


def _url(v: str) -> str:
    p = urlsplit(v)
    if p.scheme != "https" or not p.hostname:
        raise ApiError(400, f"Only https URLs are accepted: {v[:80]}")
    return v


def _draft(draft_id: str) -> dict:
    if not drafting.DRAFT_ID_RE.match(draft_id):
        raise ApiError(404, "Draft not found.")
    state = drafting.get_state(draft_id)
    if not state:
        raise ApiError(404, "Draft not found.")
    return state


def _base_url() -> str:
    base = _BASE_URL.get()
    if not base:
        raise ApiError(500, "Cannot determine public base URL.")
    return base


def _publication(slug: str) -> dict:
    pub = publications.load(slug)
    if pub is None:
        raise ApiError(404, "Publication not found.")
    return pub


def _channel(name: str):
    ch = channels.get(name)
    if ch is None:
        raise ApiError(404, "Unknown channel.")
    return ch


def _pub_for(state: dict):
    """The draft's publication record, or None when it has none (legacy behaviour then applies)."""
    return publications.find_for_draft(state)


def _sync(pub: dict, channel: str, record: dict) -> None:
    """Mirror a recorded share onto the draft. The publication record already holds the truth, so a failure here
    must not turn a recorded post into an error."""
    try:
        publications.sync_draft(pub, channel, record)
    except Exception as e:
        print(f"could not mirror {channel} record onto draft {pub.get('draft_id')}: {type(e).__name__}")


def _share_body(body: dict) -> dict:
    link = body.get("link_channel")
    if link is not None and (not isinstance(link, str) or len(link) > 32):
        raise ApiError(400, "'link_channel' must be a channel name.")
    return {"commentary": _text(body, "commentary", 3000, required=False), "link_channel": link or "site"}


def _now() -> str:
    return datetime.now(timezone.utc).isoformat()


def _view(state: dict) -> dict:
    out = dict(state)
    if state["version"]:
        out["current"] = drafting.render_markdown(state)
    return out


# ---------- routes ----------

def get_topics(q, body):
    doc = topics.latest(q.get("date"))
    if not doc:
        raise ApiError(404, "No topics yet. POST /topics/refresh to generate today's suggestions.")
    return 200, doc


def refresh_topics(q, body):
    _invoke_worker({"action": "daily_topics"})
    return 202, {"message": "Generating topics; poll GET /topics in about a minute."}


def _topic_from(body: dict) -> dict:
    if body.get("topic_id"):
        topic = topics.find(_text(body, "topic_id", 40))
        if not topic:
            raise ApiError(404, "Unknown topic_id.")
        return topic
    if isinstance(body.get("topic"), dict):
        t = body["topic"]
        return {"id": "custom", "title": _text(t, "title", 300), "thesis": _text(t, "thesis", 1000, False),
                "source_urls": [_url(u) for u in (t.get("source_urls") or [])[:5]], "sources": []}
    raise ApiError(400, "Provide 'topic_id' or 'topic': {title, thesis?, source_urls?}.")


def estimate(q, body):
    """Cost projection for every profile against the budget. Free; nothing is generated."""
    _topic_from(body)  # validates the request shape the same way POST /drafts does
    return 200, pricing.estimate_all(drafting.resolve_budget(body.get("budget_usd")))


def create_draft(q, body):
    notes = _text(body, "notes", 4000, required=False)
    topic = _topic_from(body)
    profile = pricing.get_profile(body.get("profile") or config.DEFAULT_PROFILE)
    budget = drafting.resolve_budget(body.get("budget_usd"))
    proj = pricing.estimate_generate(profile)
    if proj["worst_case_usd"] > budget:   # gate: refuse before anything is spent
        return 402, {"error": (f"Profile '{profile.name}' could cost up to ${proj['worst_case_usd']:.4f}, over the "
                               f"${budget:.2f} budget. Pick a cheaper profile or raise budget_usd."),
                     "estimate": pricing.estimate_all(budget)}
    state = drafting.new_draft(topic, notes, profile.name, budget)
    _invoke_worker({"action": "generate_draft", "draft_id": state["id"]})
    return 202, {"id": state["id"], "status": state["status"], "profile": profile.name, "budget_usd": budget,
                 "projected": proj}


def list_drafts(q, body):
    keys = sorted((k for k in store.list_keys("drafts/") if k.endswith("/state.json")), reverse=True)[:30]
    items = []
    for k in keys:
        s = store.get_json(k)
        items.append({x: s.get(x) for x in ("id", "status", "version", "created", "updated", "profile", "spent_usd", "budget_usd")}
                     | {"title": s["topic"].get("title")})
    return 200, {"drafts": items}


def get_draft(q, body, draft_id):
    return 200, _view(_draft(draft_id))


def get_version(q, body, draft_id, n):
    state = _draft(draft_id)
    if not 1 <= int(n) <= state["version"]:
        raise ApiError(404, "Version not found.")
    return 200, drafting.render_markdown(state, version=int(n))


def feedback(q, body, draft_id):
    state = _draft(draft_id)
    if state["status"] in drafting.BUSY:
        raise ApiError(409, f"Draft is {state['status']}; wait for it to finish.")
    if not state["version"]:
        raise ApiError(409, "No draft version exists yet.")
    text = _text(body, "feedback", 8000)
    if body.get("budget_usd") is not None:   # explicit top-up, still bounded by the ceiling
        state["budget_usd"] = max(state["budget_usd"], drafting.resolve_budget(body["budget_usd"]))
    p = pricing.get_profile(state["profile"])
    pricing.require_headroom(state["budget_usd"], state["spent_usd"], pricing.worst_revision(p), "This revision")
    state.update(status="revising", error=None, approved_version=None)
    drafting.save_state(state)
    _invoke_worker({"action": "revise_draft", "draft_id": draft_id, "feedback": text})
    return 202, {"id": draft_id, "status": "revising"}


def approve(q, body, draft_id):
    state = _draft(draft_id)
    if state["status"] != "awaiting_review":
        raise ApiError(409, f"Only drafts awaiting review can be approved (status: {state['status']}).")
    state.update(status="approved", approved_version=state["version"],
                 approved_at=datetime.now(timezone.utc).isoformat())
    drafting.save_state(state)
    return 200, {"id": draft_id, "status": "approved", "approved_version": state["version"]}


def publish_site(q, body, draft_id):
    pub, created = publications.publish(_draft(draft_id))
    return (201 if created else 200), {"created": created, "publication": publications.owner_view(pub, _base_url())}


def channel_guide(q, body, slug, channel):
    pub, ch = _publication(slug), _channel(channel)
    fn = channels.hook(ch, "guide")
    if not fn:
        raise ApiError(400, "This channel has no guide.")
    return 200, fn(pub, publications.site_url(pub, _base_url()))


def channel_record(q, body, slug, channel):
    pub, ch = _publication(slug), _channel(channel)
    fn = channels.hook(ch, "validate_url")
    if not fn:
        raise ApiError(400, "This channel does not accept recorded URLs.")
    url = fn(_url(_text(body, "url", 500)), body)
    record = {"status": "published", "url": url, "mode": "manual", "recorded_at": _now()}
    pub = publications.update_channel(slug, channel, record)
    publications.sync_draft(pub, channel, record)
    return 200, {"slug": slug, "channel": channel, "record": record}


def channel_share(q, body, slug, channel):
    pub, ch = _publication(slug), _channel(channel)
    fn = channels.hook(ch, "share")
    if not fn:
        raise ApiError(400, "This channel cannot be shared to.")
    clean = _share_body(body)
    state = drafting.get_state(pub["draft_id"]) or {}   # a deleted draft must not block sharing
    record = fn(pub, publications.site_url(pub, _base_url()), clean, state)   # the hook saves the record
    _sync(pub, channel, record)
    return 200, {"slug": slug, "channel": channel, "record": record}


def channel_reconcile(q, body, slug, channel):
    pub, ch = _publication(slug), _channel(channel)
    fn = channels.hook(ch, "reconcile")
    if not fn:
        raise ApiError(400, "This channel has nothing to reconcile.")
    record = fn(pub, body)
    _sync(pub, channel, record)
    return 200, {"slug": slug, "channel": channel, "record": record}


def medium_publish(q, body, draft_id):
    state = _draft(draft_id)
    pub = _pub_for(state)
    site = publications.site_url(pub, _base_url()) if pub else None
    result = medium.publish_via_api(state, body.get("publish_status", "draft"), pub=pub, site_url=site)
    drafting.save_state(state)
    if pub and result.get("mode") == "api":
        ps = result["publish_status"]
        publications.update_channel(pub["slug"], "medium", {
            "status": "published" if ps == "public" else "draft", "publish_status": ps, "mode": "api",
            "post_id": result["post_id"], "url": result["url"]})
    return 200, result


def medium_record(q, body, draft_id):
    state = _draft(draft_id)
    if state.get("status") not in ("approved", "published_medium", "shared_linkedin"):
        raise ApiError(409, "Draft must be approved first.")
    url = medium.validate_url(_url(_text(body, "url", 500)), body)
    state["medium"] = {"url": url, "mode": "manual", "publish_status": "public"}
    if state["status"] == "approved":
        state["status"] = "published_medium"
    drafting.save_state(state)
    pub = _pub_for(state)
    if pub:
        publications.update_channel(pub["slug"], "medium", {
            "status": "published", "url": url, "mode": "manual", "publish_status": "public", "recorded_at": _now()})
    return 200, {"id": draft_id, "medium": state["medium"]}


def linkedin_preview(q, body, draft_id):
    state = _draft(draft_id)
    if state.get("status") not in ("approved", "published_medium", "shared_linkedin"):
        raise ApiError(409, "Draft must be approved first.")
    try:
        text = linkedin.draft_commentary(state, _text(body, "feedback", 4000, required=False), pub=_pub_for(state))
        state["linkedin"] = {**(state.get("linkedin") or {}), "commentary": text}
    finally:
        drafting.save_state(state)   # persists the cost ledger even if the call failed
    return 200, {"commentary": text, "spent_usd": state["spent_usd"], "budget_usd": state["budget_usd"]}


def linkedin_share(q, body, draft_id):
    state = _draft(draft_id)
    pub = _pub_for(state)
    if pub:   # the site is the default link target; nothing needs to be on Medium first
        rec = linkedin.share_publication(pub, publications.site_url(pub, _base_url()), _share_body(body), state)
        _sync(pub, "linkedin", rec)
        return 200, {"commentary": rec["commentary"], "post_urn": rec["post_urn"], "url": rec["url"],
                     "shared_at": rec["shared_at"]}
    if linkedin._posted(state):
        raise ApiError(409, "Already shared to LinkedIn.")
    medium_url = (state.get("medium") or {}).get("url")
    if not medium_url or (state["medium"].get("publish_status") == "draft"):
        raise ApiError(409, "Publish the article on Medium (public/unlisted) and record its URL first, "
                            "or publish to the site with POST /drafts/{id}/publish.")
    text = _text(body, "commentary", 3000, required=False) or (state.get("linkedin") or {}).get("commentary")
    if not text:
        raise ApiError(400, "No commentary. Call linkedin/preview first or pass 'commentary'.")
    result = linkedin.share(state, text, medium_url)
    state["linkedin"] = {"commentary": text, **result, "shared_at": _now()}
    state["linkedin_posted"] = True
    state["status"] = "shared_linkedin"
    drafting.save_state(state)
    return 200, state["linkedin"]


ROUTES = [
    ("GET", r"/topics", get_topics),
    ("POST", r"/topics/refresh", refresh_topics),
    ("POST", r"/estimate", estimate),
    ("POST", r"/drafts", create_draft),
    ("GET", r"/drafts", list_drafts),
    ("GET", r"/drafts/([\w-]+)", get_draft),
    ("GET", r"/drafts/([\w-]+)/versions/(\d+)", get_version),
    ("POST", r"/drafts/([\w-]+)/feedback", feedback),
    ("POST", r"/drafts/([\w-]+)/approve", approve),
    ("POST", r"/drafts/([\w-]+)/medium/publish", medium_publish),
    ("POST", r"/drafts/([\w-]+)/medium/record", medium_record),
    ("POST", r"/drafts/([\w-]+)/linkedin/preview", linkedin_preview),
    ("POST", r"/drafts/([\w-]+)/linkedin/share", linkedin_share),
    ("POST", r"/drafts/([\w-]+)/publish", publish_site),
    ("GET", r"/publications/([^/]+)/channels/([^/]+)/guide", channel_guide),
    ("POST", r"/publications/([^/]+)/channels/([^/]+)/record", channel_record),
    ("POST", r"/publications/([^/]+)/channels/([^/]+)/share", channel_share),
    ("POST", r"/publications/([^/]+)/channels/([^/]+)/reconcile", channel_reconcile),
]


def handler(event, context):
    try:
        http = event["requestContext"]["http"]
        method, path = http["method"], http["path"].rstrip("/") or "/"
        res = public.dispatch(method, path, event)   # unauthenticated allow-list; None for every other path
        if res is not None:
            return res
        supplied = (event.get("headers") or {}).get("x-api-key", "")
        expected = secrets.get().get("api_key", "")
        if not expected or not hmac.compare_digest(supplied.encode(), expected.encode()):
            return _resp(401, {"error": "Unauthorized"})

        try:
            _BASE_URL.set(public.base_url(event))
        except ApiError:
            _BASE_URL.set(None)
        try:
            body = json.loads(event.get("body") or "{}")
            if not isinstance(body, dict):
                raise ValueError
        except ValueError:
            return _resp(400, {"error": "Body must be a JSON object."})

        for m, pattern, fn in ROUTES:
            match = re.fullmatch(pattern, path)
            if m == method and match:
                status, payload = fn(event.get("queryStringParameters") or {}, body, *match.groups())
                return _resp(status, payload)
        return _resp(404, {"error": "Not found"})
    except ApiError as e:
        return _resp(e.status, {"error": e.message})
    except Exception:
        traceback.print_exc()
        return _resp(500, {"error": "Internal error"})
