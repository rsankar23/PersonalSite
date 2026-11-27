"""Runtime configuration, read from Lambda environment variables."""
import os
import xml.etree.ElementTree as ET


def _env(name: str, default: str = "") -> str:
    return os.environ.get(name, default)


REGION = _env("AWS_REGION", "us-west-2")
BUCKET = _env("BUCKET")
SECRET_ARN = _env("SECRET_ARN")
WORKER_FUNCTION = _env("WORKER_FUNCTION")

# Local development: when set, state lives on disk instead of S3/Secrets Manager (see scripts/dev_server.py).
LOCAL_DATA_DIR = _env("LOCAL_DATA_DIR")
LOCAL_BASE_URL = _env("LOCAL_BASE_URL", "http://127.0.0.1:8787")

# Model choice, effort, token caps and image model come from pricing.PROFILES.
DEFAULT_PROFILE = _env("DEFAULT_PROFILE", "economy")
TOPIC_PROFILE = _env("TOPIC_PROFILE", "economy")
DRAFT_BUDGET_USD = float(_env("DRAFT_BUDGET_USD", "0.08"))       # default per-draft spend limit
BUDGET_CEILING_USD = float(_env("BUDGET_CEILING_USD", "0.50"))   # largest budget a request may set

# Stable Image models are only offered in us-west-2.
IMAGE_REGION = _env("IMAGE_REGION", "us-west-2")

LINKEDIN_VERSION = _env("LINKEDIN_VERSION", "202610")  # YYYYMM, sent as Linkedin-Version
PUBLIC_BASE_URL = _env("PUBLIC_BASE_URL").rstrip("/")  # optional public origin for page/canonical/image URLs

AUTHOR_NAME = _env("AUTHOR_NAME", "the author")
AUTHOR_PROFILE = _env(
    "AUTHOR_PROFILE",
    "a senior GenAI engineer and architect who writes for practitioners and technical leaders",
)

# --- News feeds -------------------------------------------------------------
# Feeds come from feeds.opml (bundled with the code). Each top-level OPML folder is a category.
# Categories in OPML_AI_CATEGORIES are trusted as AI-focused; items from every other selected
# category must match an AI keyword to enter the digest.
OPML_PATH = _env("OPML_PATH", os.path.join(os.path.dirname(__file__), "feeds.opml"))
OPML_CATEGORIES = [c.strip() for c in _env(
    "OPML_CATEGORIES", "Machine Learning,Tech News,Startup,Engineering blogs,Products & Ideas").split(",") if c.strip()]
OPML_AI_CATEGORIES = [c.strip() for c in _env("OPML_AI_CATEGORIES", "Machine Learning").split(",") if c.strip()]
MAX_ITEMS_PER_FEED = int(_env("MAX_ITEMS_PER_FEED", "5"))

FALLBACK_FEEDS = [
    ("https://aws.amazon.com/blogs/machine-learning/feed/", "AWS ML Blog", "Machine Learning"),
    ("https://huggingface.co/blog/feed.xml", "Hugging Face", "Machine Learning"),
    ("https://deepmind.google/blog/rss.xml", "DeepMind", "Machine Learning"),
    ("https://openai.com/news/rss.xml", "OpenAI", "Machine Learning"),
    ("https://research.google/blog/rss/", "Google Research", "Machine Learning"),
    ("https://developer.nvidia.com/blog/feed", "NVIDIA", "Machine Learning"),
]


def load_feeds() -> list:
    """Return [(url, title, category)] from the OPML file, plus any NEWS_FEEDS extras."""
    feeds = []
    try:
        body = ET.parse(OPML_PATH).getroot().find("body")
        for folder in (body if body is not None else []):
            cat = folder.get("title") or folder.get("text") or ""
            if OPML_CATEGORIES and cat not in OPML_CATEGORIES:
                continue
            for o in folder.iter("outline"):
                url = (o.get("xmlUrl") or "").strip()
                if url.startswith(("http://", "https://")):
                    feeds.append((url, o.get("title") or o.get("text") or url, cat))
    except (OSError, ET.ParseError) as e:
        print(f"OPML unavailable ({OPML_PATH}): {e}; using fallback feeds")
    extras = [(u.strip(), u.strip(), OPML_AI_CATEGORIES[0] if OPML_AI_CATEGORIES else "")
              for u in _env("NEWS_FEEDS", "").split(",") if u.strip()]
    seen, out = set(), []
    for f in (feeds or FALLBACK_FEEDS) + extras:
        if f[0] not in seen:
            seen.add(f[0])
            out.append(f)
    return out
