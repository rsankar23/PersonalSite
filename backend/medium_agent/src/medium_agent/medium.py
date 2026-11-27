"""Medium publishing.

Medium stopped issuing new API integration tokens, so two modes exist:
  * api    - a legacy integration token is present in the secret ("medium_token"): create the post via API.
  * manual - otherwise build an export package and let the author publish it, then record the URL.
"""
from urllib.parse import urlsplit

import markdown as md

from . import drafting, net, publications, sanitize, secrets, store
from .errors import ApiError

API = "https://api.medium.com/v1"
IMPORT_URL = "https://medium.com/p/import"


def to_html(markdown_text: str, title: str) -> str:
    body = sanitize.clean(md.markdown(markdown_text, **publications.MD_EXT))
    return f"<h1>{_escape(title)}</h1>\n" + body


def _escape(s: str) -> str:
    return s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")


def _approved_render(state: dict) -> dict:
    if state.get("status") not in ("approved", "published_medium", "shared_linkedin"):
        raise ApiError(409, "Draft must be approved before publishing.")
    return drafting.render_markdown(state, version=state["approved_version"])


def _pinned(pub: dict, site_url: str) -> dict:
    """Content of a publication, in the shape of drafting.render_markdown (pinned, absolute image URLs)."""
    meta = {"title": pub["title"], "subtitle": pub["subtitle"], "tags": pub["tags"], "images": [
        {"id": i["name"], "caption": i["caption"], "key": i["key"]} for i in pub["images"]]}
    # Same as the site page: the hero shown once, on top, never repeated in the body.
    return {"meta": meta, "markdown": publications.public_markdown(pub, publications.base_of(pub, site_url),
                                                                   hero_first=True)}


def validate_url(url: str, body: dict) -> str:
    """Channel hook: a recorded Medium URL must be on medium.com unless the author uses a custom domain."""
    if urlsplit(url).hostname.split(".")[-2:] != ["medium", "com"] and not body.get("custom_domain"):
        raise ApiError(400, "Not a medium.com URL. Set custom_domain=true if you publish on a custom domain.")
    return url


def import_guide(pub: dict, site_url: str) -> dict:
    """Channel hook: steps for importing the site article into Medium (kept in step with publications_page.dart)."""
    return {"channel": "medium", "canonical_url": site_url, "import_url": IMPORT_URL, "steps": [
        "Copy the canonical URL.",
        f"Open {IMPORT_URL} and paste the URL.",
        "Check the imported draft (title, images, code blocks) and add the listed tags (Medium allows 5).",
        "Publish on Medium; the import sets your site as the canonical link.",
        f"Record the resulting Medium URL with POST /publications/{pub['slug']}/channels/medium/record.",
    ], "tags": pub["tags"][:5]}


def sync_draft(state: dict, rec: dict) -> None:
    """Channel hook: mirror the Medium channel record onto the legacy draft fields."""
    published = rec.get("status") == "published"
    state["medium"] = {"url": rec.get("url"), "mode": rec.get("mode", "manual"),
                       "publish_status": rec.get("publish_status") or ("public" if published else "draft")}
    if published and state.get("status") == "approved":
        state["status"] = "published_medium"


def build_export(state: dict, pub: dict = None, site_url: str = None) -> dict:
    r = _pinned(pub, site_url) if pub else _approved_render(state)
    meta = r["meta"]
    html = to_html(r["markdown"], meta["title"])
    base = f"drafts/{state['id']}/export"
    store.put_text(f"{base}/article.html", html, "text/html")
    store.put_text(f"{base}/article.md", r["markdown"])
    images = [{"id": i["id"], "caption": i.get("caption"), "download_url": store.presign(i["key"])}
              for i in meta.get("images", []) if "key" in i]
    out = {
        "title": meta["title"], "subtitle": meta.get("subtitle"), "tags": meta.get("tags", []),
        "html_url": store.presign(f"{base}/article.html"), "markdown_url": store.presign(f"{base}/article.md"),
        "images": images,
        "instructions": ("Open medium.com/new-story, paste the HTML/markdown body, upload the images in place of "
                         "the image links, add the tags, publish, then POST the story URL to /drafts/{id}/medium/record."),
    }
    if pub:
        out["canonical_url"] = site_url
        out["instructions"] += f" Or import {site_url} at {IMPORT_URL}, which keeps your site as the canonical link."
    return out


def publish_via_api(state: dict, publish_status: str = "draft", pub: dict = None, site_url: str = None) -> dict:
    if publish_status not in ("draft", "public", "unlisted"):
        raise ApiError(400, "publish_status must be draft, public, or unlisted.")
    token = secrets.get().get("medium_token")
    if not token:
        return {"mode": "manual", "reason": "No medium_token configured (Medium no longer issues new tokens).",
                "export": build_export(state, pub, site_url)}
    r = _pinned(pub, site_url) if pub else _approved_render(state)
    meta = r["meta"]
    auth = {"Authorization": f"Bearer {token}", "Accept": "application/json"}
    status, _, me = net.request("GET", f"{API}/me", headers=auth)
    if status != 200:
        raise ApiError(502, f"Medium rejected the token ({status}). It may have been revoked.")
    payload = {
        "title": meta["title"], "contentFormat": "html", "content": to_html(r["markdown"], meta["title"]),
        "tags": meta.get("tags", [])[:5], "publishStatus": publish_status,
    }
    if pub:
        payload["canonicalUrl"] = site_url
    status, _, res = net.request("POST", f"{API}/users/{me['data']['id']}/posts", headers=auth, json_body=payload)
    if status not in (200, 201):
        raise ApiError(502, f"Medium post creation failed ({status}): {res}")
    data = res["data"]
    result = {"url": data["url"], "post_id": data["id"], "publish_status": data["publishStatus"], "mode": "api"}
    state["medium"] = result
    if publish_status == "public":
        state["status"] = "published_medium"
    return result
