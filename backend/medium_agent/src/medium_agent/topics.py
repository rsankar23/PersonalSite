"""Daily topic suggestion: news digest -> 3-5 article pitches."""
from datetime import datetime, timezone

from . import config, llm, news, pricing, store

SYSTEM = f"""You are the editorial strategist for {config.AUTHOR_NAME}, {config.AUTHOR_PROFILE}.
The goal is to build a credible technical profile on Medium and LinkedIn around generative AI: both
the engineering (architectures, inference, evals, agents, retrieval, training and post-training) and
the business implications (cost structure, adoption, build-vs-buy, risk).

You pick article topics from a numbered news digest. Good pitches:
- have a specific, defensible thesis a practitioner could argue with, not a news recap;
- can be written at real technical depth (mechanisms, trade-offs, numbers, failure modes);
- are timely, meaning the digest gives concrete evidence for why now;
- differ from each other in subject and in angle (mix technical deep-dives with business analysis).
Only rely on facts present in the digest. Never invent benchmarks, figures, or quotes."""

PROMPT = """Today is {today}. Digest of recent items (index | source | date | title | summary):

{digest}

Pick {n_min} to {n_max} article topics. Return ONLY a JSON array inside <topics></topics> tags. Each element:
{{
  "title": "working headline, specific and technical",
  "thesis": "one-sentence claim the article argues",
  "why_now": "what in the digest makes this timely",
  "angle": "technical | business | hybrid",
  "audience": "who benefits",
  "outline": ["4-6 short section ideas"],
  "technical_depth": "the concrete mechanisms/trade-offs to cover",
  "source_indices": [indices from the digest that support it]
}}"""


def suggest(date: str = None) -> dict:
    date = date or datetime.now(timezone.utc).strftime("%Y-%m-%d")
    items = news.daily_digest()
    if not items:
        raise RuntimeError("No news items could be fetched; check feed connectivity.")
    digest = "\n".join(
        f"{i} | {it['source']} | {(it['published'] or '')[:10]} | {it['title']} | {it['summary'][:300]}"
        for i, it in enumerate(items)
    )
    p = pricing.get_profile(config.TOPIC_PROFILE)
    meter = pricing.Meter(p.rates)
    raw = llm.generate(
        SYSTEM, PROMPT.format(today=date, digest=digest, n_min=3, n_max=5),
        model_id=p.model_id, effort=p.effort, max_tokens=min(p.max_tokens, 12000), meter=meter,
    )
    print(f"topic generation cost ${meter.usd:.4f} ({meter.in_tokens} in / {meter.out_tokens} out)")
    topics = llm.parse_json(llm.extract_tag(raw, "topics") or raw)
    out = []
    for n, t in enumerate(topics[:5], start=1):
        idx = [i for i in t.pop("source_indices", []) if isinstance(i, int) and 0 <= i < len(items)]
        t["sources"] = [{"title": items[i]["title"], "url": items[i]["url"]} for i in idx]
        t["id"] = f"{date}-t{n}"
        out.append(t)
    doc = {"date": date, "generated_at": datetime.now(timezone.utc).isoformat(), "topics": out,
           "cost_usd": round(meter.usd, 5), "profile": p.name}
    store.put_json(f"topics/{date}.json", doc)
    return doc


def latest(date: str = None) -> dict:
    if date:
        return store.get_json(f"topics/{date}.json")
    keys = sorted(store.list_keys("topics/"))
    return store.get_json(keys[-1]) if keys else None


def find(topic_id: str) -> dict:
    date = topic_id.rsplit("-t", 1)[0]
    doc = store.get_json(f"topics/{date}.json") or {}
    return next((t for t in doc.get("topics", []) if t["id"] == topic_id), None)
