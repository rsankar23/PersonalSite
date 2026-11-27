"""News gathering from RSS/Atom feeds, Hacker News (Algolia) and arXiv. No API keys needed."""
import re
import urllib.parse
import xml.etree.ElementTree as ET
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timedelta, timezone
from email.utils import parsedate_to_datetime
from typing import List, Optional

from . import config, net

ATOM = "{http://www.w3.org/2005/Atom}"
_TAG = re.compile(r"<[^>]+>")


def _clean(s: Optional[str], n: int = 500) -> str:
    return re.sub(r"\s+", " ", _TAG.sub(" ", s or "")).strip()[:n]


def _parse_date(s: Optional[str]) -> Optional[datetime]:
    if not s:
        return None
    try:
        d = parsedate_to_datetime(s)
    except (TypeError, ValueError):
        try:
            d = datetime.fromisoformat(s.replace("Z", "+00:00"))
        except ValueError:
            return None
    return d if d.tzinfo else d.replace(tzinfo=timezone.utc)


_AI = re.compile(
    r"\b(ai|a\.i\.|llms?|gpt\S*|genai|generative|machine learning|deep learning|neural|transformers?|"
    r"foundation models?|agents?|agentic|inference|diffusion|openai|anthropic|claude|gemini|copilot|rag|"
    r"embeddings?|fine-?tun\w*|deepseek|mistral|llama|nvidia|gpus?|chatbots?|prompt\w*)\b", re.IGNORECASE)


def _feed(url: str, title: str = "", category: str = "") -> List[dict]:
    root = ET.fromstring(net.fetch(url))
    source = title or urllib.parse.urlsplit(url).hostname
    out = []
    for it in root.iter("item"):
        out.append({
            "title": _clean(it.findtext("title"), 200), "url": (it.findtext("link") or "").strip(),
            "published": _parse_date(it.findtext("pubDate")), "summary": _clean(it.findtext("description")),
            "source": source,
        })
    for en in root.iter(f"{ATOM}entry"):
        link = en.find(f"{ATOM}link")
        out.append({
            "title": _clean(en.findtext(f"{ATOM}title"), 200),
            "url": (link.get("href") if link is not None else "") or "",
            "published": _parse_date(en.findtext(f"{ATOM}updated") or en.findtext(f"{ATOM}published")),
            "summary": _clean(en.findtext(f"{ATOM}summary") or en.findtext(f"{ATOM}content")),
            "source": source,
        })
    out.sort(key=lambda i: i["published"] or datetime.min.replace(tzinfo=timezone.utc), reverse=True)
    out = out[:config.MAX_ITEMS_PER_FEED]
    if category not in config.OPML_AI_CATEGORIES:   # general feeds: keep only AI-relevant items
        out = [i for i in out if _AI.search(f"{i['title']} {i['summary']}")]
    return out


def _hn(query: str, since: datetime, hits: int = 25) -> List[dict]:
    q = urllib.parse.urlencode({
        "query": query, "tags": "story", "hitsPerPage": hits,
        "numericFilters": f"created_at_i>{int(since.timestamp())},points>20",
    })
    data = net.fetch_json(f"https://hn.algolia.com/api/v1/search?{q}")
    return [{
        "title": h.get("title", ""), "url": h.get("url") or f"https://news.ycombinator.com/item?id={h['objectID']}",
        "published": _parse_date(h.get("created_at")), "summary": f"{h.get('points', 0)} points, {h.get('num_comments', 0)} comments on Hacker News",
        "source": "news.ycombinator.com",
    } for h in data.get("hits", [])]


def _arxiv(query: str, hits: int = 15) -> List[dict]:
    q = urllib.parse.urlencode({
        "search_query": query, "sortBy": "submittedDate", "sortOrder": "descending", "max_results": hits,
    })
    root = ET.fromstring(net.fetch(f"https://export.arxiv.org/api/query?{q}"))
    out = []
    for en in root.iter(f"{ATOM}entry"):
        out.append({
            "title": _clean(en.findtext(f"{ATOM}title"), 200), "url": (en.findtext(f"{ATOM}id") or "").strip(),
            "published": _parse_date(en.findtext(f"{ATOM}published")),
            "summary": _clean(en.findtext(f"{ATOM}summary")), "source": "arxiv.org",
        })
    return out


def _safe(fn, *a):
    try:
        return fn(*a)
    except Exception as e:  # one dead source must not sink the run
        print(f"news source failed: {fn.__name__}{a[:1]}: {e}")
        return []


def _finalize(items: List[dict], since: datetime, limit: int) -> List[dict]:
    seen, out = set(), []
    for it in sorted(items, key=lambda i: i["published"] or datetime.min.replace(tzinfo=timezone.utc), reverse=True):
        if not it["url"] or not it["title"] or it["url"] in seen:
            continue
        if it["published"] and it["published"] < since:
            continue
        seen.add(it["url"])
        out.append({**it, "published": it["published"].isoformat() if it["published"] else None})
    return out[:limit]


def daily_digest(hours: int = 72, limit: int = 80) -> List[dict]:
    since = datetime.now(timezone.utc) - timedelta(hours=hours)
    jobs = [(_feed, *f) for f in config.load_feeds()]
    jobs += [(_hn, "LLM OR GenAI OR agents OR \"language model\"", since), (_hn, "AI inference OR RAG OR fine-tuning", since)]
    jobs += [(_arxiv, "cat:cs.CL OR cat:cs.AI OR cat:cs.LG")]
    with ThreadPoolExecutor(16) as ex:
        results = list(ex.map(lambda j: _safe(j[0], *j[1:]), jobs))
    return _finalize([i for r in results for i in r], since, limit)


def search(topic: str, days: int = 30, limit: int = 12) -> List[dict]:
    """Targeted lookup for a user-chosen topic."""
    since = datetime.now(timezone.utc) - timedelta(days=days)
    words = re.findall(r"[A-Za-z0-9\-\.]{3,}", topic)[:8]
    terms = " ".join(words)
    arxiv_query = " AND ".join(f"all:{w}" for w in words[:4]) or "cat:cs.AI"
    with ThreadPoolExecutor(2) as ex:
        hn = ex.submit(_safe, _hn, terms, since, 15)
        ax = ex.submit(_safe, _arxiv, arxiv_query, 10)
        items = hn.result() + ax.result()
    return _finalize(items, since, limit)
