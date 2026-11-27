"""Cost model, quality profiles and per-draft budget enforcement.

Prices are USD list prices gathered from public sources in Nov 2026 and are deliberately rounded UP where
sources disagree. Verify them against the Bedrock pricing page and edit them here if they drift. The
worst-case figure is a hard bound: input size is capped per profile and output is capped by max_tokens
(thinking tokens included), so one model call cannot exceed it.
"""
from dataclasses import dataclass

from .errors import ApiError

# Conservative chars-per-token (Haiku 5.5's tokenizer emits ~30% more tokens than earlier Claude models).
CHARS_PER_TOKEN = 3.0
PROMPT_OVERHEAD_CHARS = 12_000   # system prompt + instructions + topic + author notes
WORDS_TO_TOKENS = 1.4
CHARS_PER_WORD = 8

# (input, output) USD per 1M tokens.
RATES = {"haiku": (0.10, 0.50), "sonnet": (2.00, 10.00), "opus": (4.00, 20.00)}
HAIKU_LONG_CONTEXT_TOKENS = 100_000   # above this Haiku 5.5 bills ~5x; profiles are sized to stay below
IMAGE_USD = {"core": 0.04, "ultra": 0.14}


@dataclass(frozen=True)
class Profile:
    name: str
    description: str
    model_id: str
    rates: str                 # key into RATES
    effort: str
    max_tokens: int            # hard cap on thinking + answer per call
    typical_thinking: int      # expected thinking tokens, used only for the "expected" figure
    words: tuple               # (min, max) article length
    source_pages: int
    page_chars: int
    image_model_id: str
    image_tier: str            # key into IMAGE_USD
    max_images: int
    commentary_max_tokens: int = 6000

    @property
    def source_chars(self) -> int:
        return self.source_pages * self.page_chars


PROFILES = {
    "economy": Profile(
        "economy", "Claude Haiku 5.5, low effort, 1 hero image (Stable Image Core)",
        "global.anthropic.claude-haiku-5-5", "haiku", "low", 20_000, 3_000, (1200, 1800),
        6, 8_000, "stability.stable-image-core-v1:1", "core", 1),
    "standard": Profile(
        "standard", "Claude Sonnet 5.5, high effort, 3 images (Stable Image Core)",
        "global.anthropic.claude-sonnet-5-5", "sonnet", "high", 32_000, 8_000, (1800, 2600),
        8, 12_000, "stability.stable-image-core-v1:1", "core", 3),
    "premium": Profile(
        "premium", "Claude Opus 5.5, xhigh effort, 4 images (Stable Image Ultra)",
        "global.anthropic.claude-opus-5-5", "opus", "xhigh", 48_000, 20_000, (1800, 2800),
        10, 14_000, "stability.stable-image-ultra-v1:1", "ultra", 4),
}


def get_profile(name: str) -> Profile:
    if name not in PROFILES:
        raise ApiError(400, f"Unknown profile '{name}'. Choose one of: {', '.join(PROFILES)}.")
    return PROFILES[name]


def text_cost(rates: str, in_tokens: float, out_tokens: float) -> float:
    r_in, r_out = RATES[rates]
    return (in_tokens * r_in + out_tokens * r_out) / 1_000_000


def _input_tokens(p: Profile, extra_chars: int = 0) -> float:
    tokens = (PROMPT_OVERHEAD_CHARS + p.source_chars + extra_chars) / CHARS_PER_TOKEN
    if p.rates == "haiku" and tokens > HAIKU_LONG_CONTEXT_TOKENS:
        raise RuntimeError("Profile would cross Haiku's long-context price tier; shrink its source budget.")
    return tokens


def estimate_generate(p: Profile) -> dict:
    """First draft: one text call plus up to max_images images."""
    t_in = _input_tokens(p)
    article_tokens = p.words[1] * WORDS_TO_TOKENS
    images = p.max_images * IMAGE_USD[p.image_tier]
    expected = text_cost(p.rates, t_in, article_tokens + p.typical_thinking) + images
    worst = text_cost(p.rates, t_in, p.max_tokens) + images
    return {"expected_usd": round(expected, 4), "worst_case_usd": round(worst, 4)}


def worst_revision(p: Profile) -> float:
    """Revision: article + metadata are fed back in. Cached images are free; new ones are not counted
    here because the image step is budget-limited separately."""
    extra = p.words[1] * CHARS_PER_WORD + 6_000
    return round(text_cost(p.rates, _input_tokens(p, extra), p.max_tokens), 4)


def expected_revision(p: Profile) -> float:
    extra = p.words[1] * CHARS_PER_WORD + 6_000
    return round(text_cost(p.rates, _input_tokens(p, extra), p.words[1] * WORDS_TO_TOKENS + p.typical_thinking), 4)


def worst_commentary(p: Profile) -> float:
    article_chars = p.words[1] * CHARS_PER_WORD
    return round(text_cost(p.rates, (4_000 + article_chars) / CHARS_PER_TOKEN, p.commentary_max_tokens), 4)


def estimate_all(budget: float) -> dict:
    out = {}
    for name, p in PROFILES.items():
        e = estimate_generate(p)
        out[name] = {
            "description": p.description, **e,
            "revision_expected_usd": expected_revision(p), "revision_worst_case_usd": worst_revision(p),
            "fits_budget": e["worst_case_usd"] <= budget,
        }
    return {"budget_usd": budget, "profiles": out,
            "note": "Worst case is a hard cap (token limits are enforced). Expected is a typical run. "
                    "Excludes AWS infrastructure (Lambda/S3/Secrets Manager: well under 1 cent per draft)."}


class Meter:
    """Accumulates actual token spend from Bedrock usage metadata."""

    def __init__(self, rates: str):
        self.rates, self.usd, self.in_tokens, self.out_tokens = rates, 0.0, 0, 0

    def add(self, in_tokens: int, out_tokens: int) -> None:
        self.in_tokens += in_tokens
        self.out_tokens += out_tokens
        self.usd += text_cost(self.rates, in_tokens, out_tokens)


def require_headroom(budget: float, spent: float, worst_next: float, what: str) -> None:
    if spent + worst_next > budget + 1e-9:
        raise ApiError(402, (
            f"{what} could cost up to ${worst_next:.4f}, but only ${max(budget - spent, 0):.4f} of the "
            f"${budget:.2f} draft budget remains (spent ${spent:.4f}). Raise budget_usd or pick a cheaper profile."))
