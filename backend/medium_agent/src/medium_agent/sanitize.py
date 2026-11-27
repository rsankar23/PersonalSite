"""Allow-list HTML sanitiser (stdlib only). Re-emits only known tags and attributes."""
import html
import re
from html.parser import HTMLParser

ALLOWED = {"p", "br", "hr", "h1", "h2", "h3", "h4", "h5", "h6", "ul", "ol", "li", "blockquote", "pre", "code",
           "em", "strong", "b", "i", "del", "s", "a", "img", "table", "thead", "tbody", "tr", "th", "td",
           "sup", "sub", "figure", "figcaption"}
DROP_WITH_CONTENT = {"script", "style", "iframe", "object", "embed", "noscript", "template", "textarea", "svg", "math"}
VOID = {"br", "hr", "img"}
_CODE_CLASS = re.compile(r"^language-[A-Za-z0-9_+#.-]{1,30}$")
_STRIP = re.compile(r"[\x00-\x20\x7f]")
_SCHEME = re.compile(r"^([^:/?#]*):")


def _scheme(value: str):
    """Lower-cased scheme of a URL after stripping control characters and whitespace, or '' when none."""
    m = _SCHEME.match(_STRIP.sub("", value).lower())
    return m.group(1) if m else ""


def _safe_url(value: str, attr: str) -> bool:
    scheme = _scheme(value)
    if attr == "href":
        return scheme in ("", "http", "https", "mailto")
    return scheme in ("http", "https")


class _Cleaner(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.out, self.stack, self.skip = [], [], []

    def _attrs(self, tag, attrs):
        a = {k: (v or "") for k, v in attrs}
        keep = []
        if tag == "a":
            if "href" in a and _safe_url(a["href"], "href"):
                keep.append(("href", a["href"]))
            if "title" in a:
                keep.append(("title", a["title"]))
            keep.append(("rel", "noopener noreferrer"))
        elif tag == "img":
            if "src" not in a or not _safe_url(a["src"], "src"):
                return None
            keep.append(("src", a["src"]))
            keep.append(("alt", a.get("alt", "")))
            if "title" in a:
                keep.append(("title", a["title"]))
            keep.append(("loading", "lazy"))
        elif tag == "code":
            if _CODE_CLASS.match(a.get("class", "")):
                keep.append(("class", a["class"]))
        elif tag in ("th", "td"):
            if a.get("align") in ("left", "right", "center"):
                keep.append(("align", a["align"]))
        return "".join(f' {k}="{html.escape(v, quote=True)}"' for k, v in keep)

    def handle_starttag(self, tag, attrs):
        if self.skip:
            if tag in DROP_WITH_CONTENT:
                self.skip.append(tag)
            return
        if tag in DROP_WITH_CONTENT:
            self.skip.append(tag)
            return
        if tag not in ALLOWED:
            return
        rendered = self._attrs(tag, attrs)
        if rendered is None:
            return
        self.out.append(f"<{tag}{rendered}>")
        if tag not in VOID:
            self.stack.append(tag)

    def handle_startendtag(self, tag, attrs):
        if self.skip:
            return
        if tag in DROP_WITH_CONTENT or tag not in ALLOWED:
            return
        rendered = self._attrs(tag, attrs)
        if rendered is None:
            return
        self.out.append(f"<{tag}{rendered}>" if tag in VOID else f"<{tag}{rendered}></{tag}>")

    def handle_endtag(self, tag):
        if self.skip:
            if tag in DROP_WITH_CONTENT and tag in self.skip:
                while self.skip and self.skip.pop() != tag:
                    pass
            return
        if tag not in ALLOWED or tag in VOID or tag not in self.stack:
            return
        while self.stack:
            top = self.stack.pop()
            self.out.append(f"</{top}>")
            if top == tag:
                break

    def handle_data(self, data):
        if not self.skip:
            self.out.append(html.escape(data, quote=False))

    # comments, doctype, processing instructions and CDATA are dropped
    def handle_comment(self, data): pass
    def handle_decl(self, decl): pass
    def handle_pi(self, data): pass
    def unknown_decl(self, data): pass

    def finish(self) -> str:
        while self.stack:
            self.out.append(f"</{self.stack.pop()}>")
        return "".join(self.out)


_FENCE = re.compile(r"^ {0,3}(`{3,}|~{3,})")
_CODE_SPAN = re.compile(r"(`+)(?:(?!\1).)+?\1")
_DROP_BLOCK = re.compile(r"<(%s)\b.*?</\1\s*>" % "|".join(sorted(DROP_WITH_CONTENT)), re.IGNORECASE | re.DOTALL)
_HTML_TAG = re.compile(r"<!--.*?-->|<(?!https?://)/?[A-Za-z!?][^>]*>", re.DOTALL)
_STRAY_LT = re.compile(r"<(?=[A-Za-z/!?])(?!https?://)")
_LINK = re.compile(r"(!?)\[([^\]\n]*)\]\(\s*<?((?:[^\s()>]|\([^\s()]*\))*)[^()\n]*\)")
_REF_DEF = re.compile(r"^ {0,3}\[[^\]\n]+\]:\s*<?([^\s>]*)[^\n]*$", re.MULTILINE)


def _md_text(text: str) -> str:
    """Strip raw HTML and unsafe link targets from markdown prose (not code)."""
    text = _DROP_BLOCK.sub("", text)

    def prose(chunk: str) -> str:
        chunk = _HTML_TAG.sub("", chunk)
        return _STRAY_LT.sub("&lt;", chunk)

    parts, last = [], 0
    for m in _CODE_SPAN.finditer(text):   # inline code is kept verbatim
        parts.append(prose(text[last:m.start()]))
        parts.append(m.group(0))
        last = m.end()
    parts.append(prose(text[last:]))
    text = "".join(parts)

    def link(m):
        bang, label, target = m.groups()
        scheme = _scheme(html.unescape(target))
        if scheme in ("http", "https") or (not bang and scheme in ("", "mailto")):
            return m.group(0)
        return label
    text = _LINK.sub(link, text)
    return _REF_DEF.sub(lambda m: m.group(0) if _scheme(html.unescape(m.group(1))) in ("", "http", "https", "mailto") else "", text)


def clean_markdown(text: str) -> str:
    """Markdown that is safe to hand to any renderer: raw HTML (outside code) and non-http(s)/mailto link
    targets are removed. Fenced code and inline code are kept verbatim."""
    out, prose, fence = [], [], None
    for line in text.split("\n"):
        m = _FENCE.match(line)
        if fence is None:
            if m:
                if prose:
                    out.append(_md_text("\n".join(prose)))
                prose, fence = [], m.group(1)
                out.append(line)
            else:
                prose.append(line)
        else:
            out.append(line)
            if m and m.group(1)[0] == fence[0] and len(m.group(1)) >= len(fence) and not line.strip().strip(fence[0]):
                fence = None
    if prose:
        out.append(_md_text("\n".join(prose)))
    return "\n".join(out)


def clean(html_text: str) -> str:
    p = _Cleaner()
    p.feed(html_text)
    p.close()
    return p.finish()
