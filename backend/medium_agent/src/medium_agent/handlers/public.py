"""Unauthenticated, read-only routes for published articles. An explicit allow-list; anything else inside
/p/ or /public/ gets one uniform 404 so slug existence is never revealed."""
import base64
import json
import re
import traceback
from urllib.parse import urlsplit

from botocore.exceptions import ClientError

from .. import config, publications, site, store
from ..errors import ApiError

_HOST_RE = re.compile(r"^[A-Za-z0-9.-]+(:\d{1,5})?$")
_LIST = re.compile(r"/public/publications")
_DETAIL = re.compile(r"/public/publications/([^/]*)")
_PAGE = re.compile(r"/p/([^/]*)")
_IMAGE = re.compile(r"/p/([^/]*)/images/([^/]*)")
LOCAL_HOSTS = ("localhost", "127.0.0.1")


class _NotFound(Exception):
    pass


def not_found() -> dict:
    return {"statusCode": 404, "headers": {"Content-Type": "application/json", "Cache-Control": "no-store",
                                           "X-Content-Type-Options": "nosniff"},
            "body": json.dumps({"error": "Not found"})}


def csp(base: str) -> str:
    """Page CSP. Images may come from the page's own origin and the base URL's origin only."""
    p = urlsplit(base)
    origin = f" {p.scheme}://{p.netloc}" if p.scheme in ("http", "https") and p.netloc else ""
    return (f"default-src 'none'; img-src 'self'{origin}; style-src 'unsafe-inline'; base-uri 'none'; "
            "form-action 'none'; frame-ancestors 'none'")


def base_url(event: dict) -> str:
    """PUBLIC_BASE_URL if set. Otherwise, on Lambda, requestContext.domainName (set by the service, never the
    client's Host header). Only the local dev server (no domainName, LOCAL_DATA_DIR set) may use the Host
    header, and only for localhost. Raises ApiError(500) when none is usable."""
    if config.PUBLIC_BASE_URL:
        return config.PUBLIC_BASE_URL
    domain = (event.get("requestContext") or {}).get("domainName")
    if domain:
        if not isinstance(domain, str) or not _HOST_RE.fullmatch(domain):
            raise ApiError(500, "Cannot determine public base URL.")
        return f"https://{domain}"
    if config.LOCAL_DATA_DIR:
        host = (event.get("headers") or {}).get("host") or ""
        if isinstance(host, str) and _HOST_RE.fullmatch(host) and host.split(":")[0] in LOCAL_HOSTS:
            return f"http://{host}"
        return config.LOCAL_BASE_URL
    raise ApiError(500, "Cannot determine public base URL.")


def get_published(slug: str):
    pub = publications.load(slug)
    chans = pub.get("channels") if pub else None
    rec = chans.get("site") if isinstance(chans, dict) else None
    return pub if isinstance(rec, dict) and rec.get("status") == "published" else None


def detail_view(pub: dict, base: str) -> dict:
    return publications.detail(pub, base)


def list_view(base: str) -> list:
    return publications.list_view(base)


def _json(payload, max_age: int = 60) -> dict:
    return {"statusCode": 200, "isBase64Encoded": False,
            "headers": {"Content-Type": "application/json", "Cache-Control": f"public, max-age={max_age}",
                        "X-Content-Type-Options": "nosniff"},
            "body": json.dumps(payload, default=str)}


def _need(pub):
    if pub is None:
        raise _NotFound()
    return pub


def _route(path: str, event: dict):
    """Returns (headers, body_bytes_or_str, is_base64) for an allow-listed path; raises _NotFound otherwise."""
    if _LIST.fullmatch(path):
        r = _json({"publications": list_view(base_url(event))})
        return r["headers"], r["body"], False
    m = _DETAIL.fullmatch(path)
    if m:
        pub = _need(get_published(m.group(1)))
        r = _json(detail_view(pub, base_url(event)))
        return r["headers"], r["body"], False
    m = _IMAGE.fullmatch(path)
    if m:
        pub = _need(get_published(m.group(1)))
        if not publications.IMAGE_ID_RE.fullmatch(m.group(2)):
            raise _NotFound()
        imgs = pub.get("images")
        img = next((i for i in imgs if isinstance(i, dict) and i.get("id") == m.group(2)), None) \
            if isinstance(imgs, list) else None
        if not img or not img.get("key") or not img.get("content_type"):
            raise _NotFound()
        try:
            data = store.get_bytes(img["key"])
        except (KeyError, ClientError):
            traceback.print_exc()
            raise _NotFound()
        return ({"Content-Type": img["content_type"], "Cache-Control": "public, max-age=31536000, immutable",
                 "X-Content-Type-Options": "nosniff"}, data, True)
    m = _PAGE.fullmatch(path)
    if m:
        pub = _need(get_published(m.group(1)))
        base = base_url(event)
        html = site.render_article_html(pub, base)
        return ({"Content-Type": "text/html; charset=utf-8", "Cache-Control": "public, max-age=300",
                 "Content-Security-Policy": csp(base), "Referrer-Policy": "strict-origin-when-cross-origin",
                 "X-Content-Type-Options": "nosniff"}, html, False)
    raise _NotFound()


def dispatch(method: str, path: str, event: dict):
    """Response dict for /p/ and /public/ paths, or None for any other path."""
    if not (path.startswith("/p/") or path.startswith("/public/")):
        return None
    if method not in ("GET", "HEAD"):
        return not_found()
    try:
        headers, body, is_b64 = _route(path, event)
    except (_NotFound, ApiError):
        return not_found()
    if method == "HEAD":
        size = len(body) if isinstance(body, bytes) else len(body.encode())
        return {"statusCode": 200, "headers": {**headers, "Content-Length": str(size)}, "body": "",
                "isBase64Encoded": False}
    if is_b64:
        return {"statusCode": 200, "headers": headers, "body": base64.b64encode(body).decode(), "isBase64Encoded": True}
    return {"statusCode": 200, "headers": headers, "body": body, "isBase64Encoded": False}
