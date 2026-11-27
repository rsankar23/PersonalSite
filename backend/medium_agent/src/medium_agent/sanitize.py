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


def clean(html_text: str) -> str:
    p = _Cleaner()
    p.feed(html_text)
    p.close()
    return p.finish()
