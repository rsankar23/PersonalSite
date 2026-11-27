"""Article drafting, revision on feedback, image generation, cost ledger and rendering."""
import hashlib
import re
import uuid
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timezone

from . import config, llm, net, news, pricing, store
from .errors import ApiError

DRAFT_ID_RE = re.compile(r"^\d{8}-[0-9a-f]{8}$")
BUSY = ("queued", "generating", "revising")


def system_prompt(p: pricing.Profile) -> str:
    n = p.max_images
    images = (
        f"- Place exactly {n} image placeholder{'s' if n > 1 else ''} in the article as {{{{image:ID}}}} on its own "
        f"line; each ID must match an entry in metadata.images. The first is the hero (16:9) directly under the subtitle."
        if n else "- Do not include images.")
    return f"""You are the ghostwriter for {config.AUTHOR_NAME}, {config.AUTHOR_PROFILE}. You write Medium
articles that build a technical reputation in generative AI.

Voice and craft
- First person where it adds authority, otherwise direct and precise. Write for engineers and technical
  leaders; assume they know what a transformer and a vector database are. Do not explain basics.
- Use exact technical language: name mechanisms (KV cache, speculative decoding, MoE routing, RLVR,
  hybrid retrieval, rerankers, eval harnesses), state complexity and cost relationships, and explain
  failure modes and trade-offs. Include short code, pseudo-code, or equations (in fenced blocks) where
  they carry meaning.
- Medium style: a headline with a clear claim, a subtitle that sharpens it, a hook in the first three
  sentences, short paragraphs, descriptive H2/H3 headings, at most one pull quote (> blockquote), and a
  conclusion with a concrete takeaway. Open with a "TL;DR" of 3 bullets.
- Business framing belongs alongside the technical argument: unit economics, latency/cost curves,
  adoption risk, organizational impact.
- Avoid filler, hype words, and generic AI-written phrasing. Prefer the specific number or mechanism.

Accuracy rules (strict)
- Make factual claims (releases, benchmarks, prices, dates, quotes) only if they appear in the provided
  source material, and link them inline to that source. Never invent figures or citations.
- Where you reason beyond the sources, mark it as your analysis ("my read", "an inference").
- If a point needs verification, list it under open_questions in the metadata instead of asserting it.

Images
{images}
- Image prompts: conceptual, clean technical illustration (isometric systems diagrams, abstract data
  flow, layered architecture, dark or light minimal palette). Image models render text badly, so prompts
  must NOT request words, labels, numbers, or logos. Describe composition, colors, and style."""


FORMAT = """Output format (exactly two tagged blocks, nothing else):
<metadata>
{
  "title": "...", "subtitle": "...", "seo_description": "<=155 chars",
  "tags": ["up to 5 Medium tags"],
  "images": [{"id": "hero", "prompt": "...", "alt": "...", "caption": "...", "aspect_ratio": "16:9"}],
  "sources": [{"title": "...", "url": "..."}],
  "change_notes": "what changed vs the previous version, or 'initial draft'",
  "open_questions": ["claims the author should verify before publishing"]
}
</metadata>
<article>
Markdown body. Start with the subtitle as an italic line, do not repeat the H1 title.
</article>"""

WRITE_PROMPT = """Write the article.

Topic: {title}
Thesis / angle: {thesis}
Planned outline: {outline}
Technical depth to cover: {depth}
Author notes: {notes}
Target length: {wmin} to {wmax} words.

Source material (use only these for factual claims):
{sources}

"""

REVISE_PROMPT = """Revise the article below according to the author's feedback. Preserve what the author did not
ask to change. Keep the same output format. Keep image ids stable and keep the prompt text of any image
the author did not ask to change (changed prompts trigger paid regeneration). Stay within {wmax} words.

Author feedback (apply all of it):
{feedback}

Previous feedback history:
{history}

Current metadata:
{meta}

Current article:
{article}

Source material (use only these for factual claims):
{sources}

"""


# ---------- state ----------

def _now():
    return datetime.now(timezone.utc).isoformat()


def state_key(draft_id): return f"drafts/{draft_id}/state.json"
def version_key(draft_id, v, name): return f"drafts/{draft_id}/v{v}/{name}"


def get_state(draft_id: str) -> dict:
    return store.get_json(state_key(draft_id))


def save_state(state: dict) -> None:
    state["updated"] = _now()
    store.put_json(state_key(state["id"]), state)


def resolve_budget(requested) -> float:
    if requested is None:
        return config.DRAFT_BUDGET_USD
    if isinstance(requested, bool) or not isinstance(requested, (int, float)) or requested <= 0:
        raise ApiError(400, "budget_usd must be a positive number.")
    if requested > config.BUDGET_CEILING_USD:
        raise ApiError(400, f"budget_usd exceeds the configured ceiling of ${config.BUDGET_CEILING_USD:.2f}.")
    return float(requested)


def new_draft(topic: dict, notes: str, profile: str, budget: float) -> dict:
    draft_id = f"{datetime.now(timezone.utc):%Y%m%d}-{uuid.uuid4().hex[:8]}"
    state = {
        "id": draft_id, "status": "queued", "topic": topic, "notes": notes, "version": 0,
        "profile": profile, "budget_usd": budget, "spent_usd": 0.0, "ledger": [],
        "created": _now(), "feedback_history": [], "medium": None, "linkedin": None, "error": None,
    }
    save_state(state)
    return state


def charge(state: dict, label: str, usd: float) -> None:
    state["spent_usd"] = round(state.get("spent_usd", 0.0) + usd, 6)
    state["ledger"].append({"item": label, "usd": round(usd, 6), "at": _now()})


def remaining(state: dict) -> float:
    return state["budget_usd"] - state.get("spent_usd", 0.0)


# ---------- sources ----------

def gather_sources(topic: dict, p: pricing.Profile) -> str:
    urls = [s["url"] for s in topic.get("sources", [])]
    urls += list(topic.get("source_urls", []))
    found = news.search(topic.get("title", ""))
    urls += [i["url"] for i in found]
    seen = set()
    unique = [u for u in urls if not (u in seen or seen.add(u))][:p.source_pages]
    with ThreadPoolExecutor(5) as ex:
        texts = list(ex.map(lambda u: net.page_text(u, limit=p.page_chars), unique))
    titles = {s["url"]: s["title"] for s in topic.get("sources", [])} | {i["url"]: i["title"] for i in found}
    blocks = []
    for u, t in zip(unique, texts):
        if t:
            blocks.append(f"### {titles.get(u, u)}\nURL: {u}\n{t}")
        elif u in titles:
            blocks.append(f"### {titles[u]}\nURL: {u}\n(full text unavailable; headline only)")
    text = "\n\n".join(blocks) or "(no source text could be retrieved; keep claims general and flag everything as unverified)"
    return text[:p.source_chars]   # hard cap keeps the worst-case cost estimate valid


# ---------- model output ----------

def _parse(raw: str):
    meta_blob, article = llm.extract_tag(raw, "metadata"), llm.extract_tag(raw, "article")
    if not meta_blob or not article:
        raise RuntimeError("Model output missing <metadata> or <article> block.")
    meta = llm.parse_json(meta_blob)
    meta["tags"] = [str(t)[:25] for t in meta.get("tags", [])][:5]
    return meta, article


def _image_key(draft_id: str, prompt: str, aspect: str, model_id: str) -> str:
    h = hashlib.sha256(f"{model_id}|{aspect}|{prompt}".encode()).hexdigest()[:16]
    return f"drafts/{draft_id}/images/{h}.png"


def _make_images(state: dict, meta: dict, p: pricing.Profile) -> None:
    """Render images, newly generated ones only, within the remaining budget. Cached prompts are free."""
    price = pricing.IMAGE_USD[p.image_tier]
    images = meta.get("images", [])[:p.max_images]
    todo = []
    for img in images:
        aspect = img.get("aspect_ratio", "16:9")
        img["key"] = _image_key(state["id"], img["prompt"], aspect, p.image_model_id)
        if not store.get_json(img["key"] + ".ok"):
            todo.append(img)
    affordable = max(int(remaining(state) // price), 0) if price else len(todo)
    for img in todo[affordable:]:
        img.pop("key", None)
        img["error"] = "Skipped: draft budget exhausted."

    def one(img):
        try:
            store.put_bytes(img["key"], llm.generate_image(img["prompt"], p.image_model_id, img.get("aspect_ratio", "16:9")), "image/png")
            store.put_json(img["key"] + ".ok", True)
            return img
        except Exception as e:
            img["error"] = str(e)[:300]
            img.pop("key", None)

    with ThreadPoolExecutor(4) as ex:
        done = [i for i in ex.map(one, todo[:affordable]) if i]
    if done:
        charge(state, f"{len(done)} image(s) via {p.image_tier}", price * len(done))
    meta["images"] = images


def _commit(state: dict, raw: str, p: pricing.Profile) -> None:
    meta, article = _parse(raw)
    _make_images(state, meta, p)
    v = state["version"] + 1
    store.put_text(version_key(state["id"], v, "article.md"), article)
    store.put_json(version_key(state["id"], v, "meta.json"), meta)
    state.update(version=v, status="awaiting_review", error=None)


def _text_call(state: dict, p: pricing.Profile, label: str, system: str, prompt: str) -> str:
    meter = pricing.Meter(p.rates)
    try:
        return llm.generate(system, prompt, p.model_id, p.effort, p.max_tokens, meter)
    finally:
        charge(state, f"{label} ({p.name}: {meter.in_tokens} in / {meter.out_tokens} out tokens)", meter.usd)


# ---------- worker operations ----------

def generate(draft_id: str) -> None:
    state = get_state(draft_id)
    p = pricing.get_profile(state["profile"])
    try:
        pricing.require_headroom(state["budget_usd"], state["spent_usd"],
                                 pricing.estimate_generate(p)["worst_case_usd"], "Drafting")
        state["status"] = "generating"; save_state(state)
        t = state["topic"]
        prompt = WRITE_PROMPT.format(
            title=t.get("title", ""), thesis=t.get("thesis") or t.get("angle") or "(author to be inferred from sources)",
            outline="; ".join(t.get("outline", [])) or "(free)", depth=t.get("technical_depth", "(maximal)"),
            notes=state.get("notes") or "(none)", wmin=p.words[0], wmax=p.words[1],
            sources=gather_sources(t, p),
        ) + FORMAT
        _commit(state, _text_call(state, p, "draft v1", system_prompt(p), prompt), p)
    except Exception as e:
        state.update(status="failed", error=f"{type(e).__name__}: {e}")
        print(state["error"])
    save_state(state)


def revise(draft_id: str, feedback: str) -> None:
    state = get_state(draft_id)
    p = pricing.get_profile(state["profile"])
    try:
        pricing.require_headroom(state["budget_usd"], state["spent_usd"], pricing.worst_revision(p), "This revision")
        v = state["version"]
        article = store.get_text(version_key(draft_id, v, "article.md"))
        meta = store.get_json(version_key(draft_id, v, "meta.json"))
        history = "\n".join(f"v{h['version']}: {h['feedback']}" for h in state["feedback_history"]) or "(none)"
        prompt = REVISE_PROMPT.format(
            feedback=feedback, history=history, meta=meta, article=article, wmax=p.words[1],
            sources=gather_sources(state["topic"], p),
        ) + FORMAT
        state["status"] = "revising"; save_state(state)
        _commit(state, _text_call(state, p, f"revision of v{v}", system_prompt(p), prompt), p)
        state["feedback_history"].append({"version": v, "feedback": feedback, "at": _now()})
    except Exception as e:
        # keep the last good version reviewable
        state.update(status="awaiting_review" if state["version"] else "failed",
                     error=f"Revision failed: {type(e).__name__}: {e}")
        print(state["error"])
    save_state(state)


# ---------- rendering ----------

PLACEHOLDER_RE = re.compile(r"^\s*\{\{image:([A-Za-z0-9_\-]+)\}\}\s*$", re.MULTILINE)


def render_markdown(state: dict, version: int = None, image_urls: bool = True) -> dict:
    v = version or state["version"]
    article = store.get_text(version_key(state["id"], v, "article.md"))
    meta = store.get_json(version_key(state["id"], v, "meta.json"))
    imgs = {i["id"]: i for i in meta.get("images", [])}

    def sub(m):
        i = imgs.get(m.group(1))
        if not i or "key" not in i:
            return ""
        url = store.presign(i["key"]) if image_urls else i["key"]
        cap = f"\n*{i['caption']}*" if i.get("caption") else ""
        return f"![{i.get('alt', '')}]({url}){cap}"

    return {"version": v, "meta": meta, "markdown": PLACEHOLDER_RE.sub(sub, article)}
