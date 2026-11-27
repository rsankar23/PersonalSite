"""Server-rendered public article page. Pure function; every interpolated value is escaped."""
import html
import json
from urllib.parse import urlsplit

from . import channels, config, publications

CSS = """
:root{color-scheme:light dark}
body{margin:0;font:18px/1.7 -apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,Helvetica,Arial,sans-serif;color:#1a1a1a;background:#fff}
main{max-width:42rem;margin:0 auto;padding:2rem 1.25rem 4rem}
h1{font-size:2.2rem;line-height:1.2;margin:.2em 0}
h2,h3{line-height:1.3;margin-top:2em}
.subtitle{font-size:1.25rem;color:#555;margin:.2em 0 1em}
.meta{font-size:.9rem;color:#777}
img{max-width:100%;height:auto}
figure{margin:1.5rem 0}
figcaption{font-size:.85rem;color:#777;text-align:center}
pre{overflow:auto;background:#f5f5f5;padding:1rem;border-radius:6px;font-size:.85rem;line-height:1.5}
code{font-family:ui-monospace,SFMono-Regular,Menlo,Consolas,monospace;font-size:.9em}
blockquote{border-left:3px solid #ccc;margin:1.5rem 0;padding-left:1rem;color:#555}
table{border-collapse:collapse;display:block;overflow:auto}
th,td{border:1px solid #ddd;padding:.4rem .7rem}
a{color:#0b5fff}
footer{margin-top:3rem;padding-top:1rem;border-top:1px solid #ddd;font-size:.9rem;color:#666}
@media (prefers-color-scheme:dark){body{color:#e8e8e8;background:#111}.subtitle,.meta,figcaption,footer,blockquote{color:#aaa}pre{background:#1d1d1d}th,td{border-color:#333}a{color:#7aa7ff}}
"""


def _e(v) -> str:
    return html.escape(str(v), quote=True)


def _safe_href(url) -> bool:
    if not isinstance(url, str):
        return False
    p = urlsplit(url)
    return p.scheme == "https" and bool(p.hostname) and not any(c in url for c in "\x00\r\n\t <>\"'")


def _json_ld(data: dict) -> str:
    s = json.dumps(data, ensure_ascii=False)
    for ch, rep in (("<", "\\u003c"), (">", "\\u003e"), ("&", "\\u0026"), ("\u2028", "\\u2028"), ("\u2029", "\\u2029")):
        s = s.replace(ch, rep)
    return s


def render_article_html(pub: dict, base_url: str) -> str:
    url = publications.site_url(pub, base_url)
    hero = publications.hero_view(pub, base_url, True)
    desc = pub["seo_description"] or pub["subtitle"]
    meta = [
        f'<meta name="description" content="{_e(desc)}">',
        f'<link rel="canonical" href="{_e(url)}">',
        '<meta property="og:type" content="article">',
        f'<meta property="og:title" content="{_e(pub["title"])}">',
        f'<meta property="og:description" content="{_e(desc)}">',
        f'<meta property="og:url" content="{_e(url)}">',
        f'<meta property="og:site_name" content="{_e(config.AUTHOR_NAME)}">',
        f'<meta property="article:published_time" content="{_e(pub["published_at"])}">',
        *[f'<meta property="article:tag" content="{_e(t)}">' for t in pub["tags"]],
        f'<meta name="twitter:card" content="{"summary_large_image" if hero else "summary"}">',
        f'<meta name="twitter:title" content="{_e(pub["title"])}">',
        f'<meta name="twitter:description" content="{_e(desc)}">',
    ]
    if hero:
        meta.insert(6, f'<meta property="og:image" content="{_e(hero["url"])}">')
        meta.append(f'<meta name="twitter:image" content="{_e(hero["url"])}">')
    ld = {"@context": "https://schema.org", "@type": "Article", "headline": pub["title"], "description": desc,
          "datePublished": pub["published_at"], "author": {"@type": "Person", "name": config.AUTHOR_NAME},
          "mainEntityOfPage": url, "keywords": ", ".join(pub["tags"])}
    if hero:
        ld["image"] = hero["url"]
    body = publications.body_html(publications.public_markdown(pub, base_url, drop_hero=hero is not None))
    tags = " · ".join(_e(t) for t in pub["tags"])
    fig = ""
    if hero:
        cap = hero.get("caption")
        fig = (f'<figure><img src="{_e(hero["url"])}" alt="{_e(hero["alt"])}">'
               + (f"<figcaption>{_e(cap)}</figcaption>" if cap else "") + "</figure>")
    also = []
    for ch in channels.all_channels():
        rec = pub["channels"].get(ch.name)
        if ch.name != "site" and isinstance(rec, dict) and rec.get("status") == "published" and _safe_href(rec.get("url")):
            also.append(f'<a href="{_e(rec["url"])}" rel="noopener noreferrer">{_e(ch.label)}</a>')
    footer = f"<footer>Also on {' · '.join(also)}</footer>" if also else ""
    sub = f'<p class="subtitle">{_e(pub["subtitle"])}</p>' if pub["subtitle"] else ""
    return (f'<!doctype html>\n<html lang="en"><head><meta charset="utf-8">'
            f'<meta name="viewport" content="width=device-width, initial-scale=1">'
            f'<title>{_e(pub["title"])}</title>\n' + "\n".join(meta) +
            f'\n<script type="application/ld+json">{_json_ld(ld)}</script>\n<style>{CSS}</style></head><body><main>'
            f'<article><header><h1>{_e(pub["title"])}</h1>{sub}'
            f'<p class="meta"><time datetime="{_e(pub["published_at"])}">{_e(pub["published_at"][:10])}</time>'
            f'{" · " + tags if tags else ""}</p></header>{fig}\n{body}\n{footer}</article></main></body></html>\n')
