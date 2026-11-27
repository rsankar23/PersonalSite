"""HTTP helpers. Fetches are SSRF-guarded because URLs originate from feeds and user input."""
import ipaddress
import json
import socket
import urllib.error
import urllib.parse
import urllib.request
from html.parser import HTMLParser

USER_AGENT = "MediumAgent/1.0 (+personal research tool)"
MAX_BYTES = 2_000_000


class _NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


def _assert_public(url: str) -> None:
    parts = urllib.parse.urlsplit(url)
    if parts.scheme not in ("http", "https") or not parts.hostname:
        raise ValueError(f"Unsupported URL: {url}")
    for info in socket.getaddrinfo(parts.hostname, parts.port or 443):
        ip = ipaddress.ip_address(info[4][0])
        if not ip.is_global:
            raise ValueError(f"Refusing non-public address for {parts.hostname}")


def fetch(url: str, timeout: int = 15, max_redirects: int = 4, headers: dict = None) -> bytes:
    opener = urllib.request.build_opener(_NoRedirect)
    for _ in range(max_redirects + 1):
        _assert_public(url)
        req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT, **(headers or {})})
        try:
            with opener.open(req, timeout=timeout) as r:
                return r.read(MAX_BYTES)
        except urllib.error.HTTPError as e:
            if e.code in (301, 302, 303, 307, 308) and e.headers.get("Location"):
                url = urllib.parse.urljoin(url, e.headers["Location"])
                continue
            raise
    raise RuntimeError("Too many redirects")


def request(method: str, url: str, headers: dict = None, json_body=None, data: bytes = None, timeout: int = 30):
    """Call a trusted, fixed API host. Returns (status, response_headers, parsed_body)."""
    h = {"User-Agent": USER_AGENT, **(headers or {})}
    if json_body is not None:
        data = json.dumps(json_body).encode()
        h["Content-Type"] = "application/json"
    req = urllib.request.Request(url, data=data, headers=h, method=method)
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            status, rh, raw = r.status, dict(r.headers), r.read()
    except urllib.error.HTTPError as e:
        status, rh, raw = e.code, dict(e.headers), e.read()
    try:
        body = json.loads(raw) if raw else None
    except ValueError:
        body = raw.decode("utf-8", errors="replace")[:500]
    return status, rh, body


def fetch_json(url: str, **kw):
    return json.loads(fetch(url, **kw))


class _TextExtractor(HTMLParser):
    SKIP = {"script", "style", "nav", "footer", "header", "aside", "form", "noscript", "svg"}

    def __init__(self):
        super().__init__()
        self.parts, self._skip = [], 0

    def handle_starttag(self, tag, attrs):
        if tag in self.SKIP:
            self._skip += 1
        elif tag in ("p", "br", "li", "h1", "h2", "h3", "h4", "pre", "tr"):
            self.parts.append("\n")

    def handle_endtag(self, tag):
        if tag in self.SKIP and self._skip:
            self._skip -= 1

    def handle_data(self, data):
        if not self._skip and data.strip():
            self.parts.append(data.strip() + " ")


def page_text(url: str, limit: int = 14000) -> str:
    """Best-effort readable text for grounding. Returns '' on any failure."""
    try:
        raw = fetch(url).decode("utf-8", errors="replace")
    except Exception:
        return ""
    p = _TextExtractor()
    p.feed(raw)
    text = "".join(p.parts)
    return "\n".join(line.strip() for line in text.splitlines() if len(line.strip()) > 40)[:limit]
