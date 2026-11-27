# Medium agent

Daily GenAI topic suggestions, model-drafted technical articles with generated images, a feedback loop before
publication, then Medium publishing and a LinkedIn share. Every draft has a hard dollar budget.

## Architecture

| Piece | Implementation |
|---|---|
| API | Lambda Function URL (`ApiFunction`), `x-api-key` header checked against Secrets Manager |
| Long jobs | `WorkerFunction` (15 min), invoked async by the API or daily by EventBridge Scheduler |
| Text | Claude on Bedrock with adaptive thinking; model and effort come from the cost profile |
| Images | Stable Image Core or Ultra (`us-west-2` only, so the stack deploys there) |
| State | One private S3 bucket: topics, draft versions, images, cost ledger |
| Secrets | One Secrets Manager secret: `api_key` (generated), `medium_token`, LinkedIn token |

News inputs: the RSS feeds in `src/medium_agent/feeds.opml` (bundled into the Lambda), plus Hacker News and
arXiv. `OPML_CATEGORIES` picks which OPML folders to read; the `Machine Learning` folder is trusted as AI content
and every other folder's items must match an AI keyword. At most 5 recent items per feed are used, and feeds that
fail (many in an older export are dead) are skipped. `NEWS_FEEDS` adds extra feed URLs. Redeploy after editing the OPML.

## Cost control

Pick a profile per draft. Figures are USD per draft from `python scripts/estimate_cost.py` (list prices as of
Nov 2026, defined in `src/medium_agent/pricing.py`; verify against the Bedrock pricing page).

| Profile | Models | Images | Expected | Worst case (hard cap) |
|---|---|---|---|---|
| `economy` (default) | Haiku 5.5, low effort | 1 (Core) | ~$0.045 | $0.052 |
| `standard` | Sonnet 5.5, high effort | 3 (Core) | ~$0.31 | $0.51 |
| `premium` | Opus 5.5, xhigh effort | 4 (Ultra) | ~$1.24 | $1.72 |

How the limit works:
- `POST /estimate` returns this table against the budget without generating anything.
- `POST /drafts` returns **402** with the estimate if the profile's worst case exceeds the budget. Nothing is spent.
- Input is size-capped per profile and output is capped by `max_tokens` (thinking included), so worst case is a real bound.
- Each draft keeps a ledger of actual token and image spend. A revision or LinkedIn copy that could push spend
  past the budget is refused (402). Images already generated for an unchanged prompt are reused for free.
- `DRAFT_BUDGET_USD` (default 0.08) is the per-draft limit; `BUDGET_CEILING_USD` (0.50) caps what any request can
  set. Using `standard` or `premium` means raising both in `.env`, which is a deliberate step.
- The daily topic list uses `TOPIC_PROFILE` (Haiku by default, under 1 cent per run).
- Not included: Secrets Manager (~$0.40/month) and negligible Lambda/S3.

## API

Public routes need no key. They are an allow-list of read-only GETs (HEAD works too); every other path or method
under `/p/` and `/public/` returns the same `404 {"error": "Not found"}`.

| Public route | Returns |
|---|---|
| `GET /public/publications` | `{"publications": [...]}` summaries, newest first |
| `GET /public/publications/{slug}` | one publication: markdown, hero, images, channel statuses |
| `GET /p/{slug}` | server-rendered HTML article page (what Medium's importer reads) |
| `GET /p/{slug}/images/{image_id}` | image bytes (immutable, cached for a year) |

Authenticated routes need the `x-api-key` header.

| Authenticated route | Purpose |
|---|---|
| `GET /topics` | today's 3-5 suggestions (`POST /topics/refresh` to regenerate) |
| `POST /estimate` | `{topic_id \| topic, budget_usd?}` -> projected cost per profile |
| `POST /drafts` | `{topic_id \| topic:{title, thesis?, source_urls?}, profile?, budget_usd?, notes?}` -> 202 |
| `GET /drafts`, `GET /drafts/{id}` | list; status, current markdown, `spent_usd` / `budget_usd`, ledger |
| `GET /drafts/{id}/versions/{n}` | any earlier version |
| `POST /drafts/{id}/feedback` | `{feedback, budget_usd?}` -> new version |
| `POST /drafts/{id}/approve` | freezes the current version |
| `POST /drafts/{id}/publish` | copy the approved draft into a publication on the site (201 new, 200 existing) |
| `GET /publications/{slug}/channels/{channel}/guide` | steps for a channel (Medium import) |
| `POST /publications/{slug}/channels/{channel}/record` | `{url, custom_domain?}` record where it was published |
| `POST /publications/{slug}/channels/{channel}/share` | `{commentary?, link_channel?}` post to a channel (LinkedIn) |
| `POST /drafts/{id}/medium/publish` | legacy: `{publish_status: draft\|public\|unlisted}` |
| `POST /drafts/{id}/medium/record` | legacy: `{url}` after you publish manually |
| `POST /drafts/{id}/linkedin/preview` | `{feedback?}` -> drafted post copy (repeatable, counts toward budget) |
| `POST /drafts/{id}/linkedin/share` | legacy: `{commentary?}`; delegates to the publication when one exists |

Statuses: `queued -> generating -> awaiting_review <-> revising -> approved -> published_medium -> shared_linkedin`
(`failed` carries an `error`). Publishing endpoints refuse anything that is not approved. Publishing to the site
does not change the draft status; distribution state lives on the publication.

## Publication model

An approved draft is published to the site channel. That copies the approved article, its metadata and its images
into publication-owned storage (`publications/{slug}.json`, `publications/{slug}/images/`), so the published
article never changes when the draft is revised later. The slug is the title plus the last 8 characters of the
draft id, so publishing is idempotent. `publications/_index.json` is a derived list that is rebuilt from the
records if it is missing. Only the `channels` part of a record changes after publishing. The site URL is never
stored: it is `PUBLIC_BASE_URL` (or the request host) plus `/p/{slug}`.

Channel status is one of `pending`, `draft`, `published`. Public responses show a channel URL only when the
status is `published`, and never expose draft ids, storage keys, LinkedIn post ids or commentary.

## Channels

A channel is one `register(Channel(...))` call in `src/medium_agent/channels.py`. Fields: `name`, `label`,
`position` (display order), `linkable` (may be the link target of a LinkedIn share), `public`, and four optional
hooks: `validate_url(url, body)`, `guide(pub, site_url)`, `share(pub, site_url, body, state)` and
`legacy_sync(draft_state, record)`. Hooks are callables or `"module:attr"` strings resolved on first use. The
generic routes (`.../channels/{channel}/guide|record|share`) look the hooks up, so a new channel needs no new
route. Built in: `site` (0), `medium` (10), `linkedin` (20).

## Publishing to the site

1. Approve a draft (`POST /drafts/{id}/approve`).
2. `POST /drafts/{id}/publish`. The response holds the owner view with the slug and the site URL.
3. Open `{base}/p/{slug}`. Set `PublicBaseUrl` (`PUBLIC_BASE_URL` in `.env`) to a stable domain before you share
   links widely: the Lambda Function URL host is not a permanent canonical address.

## Medium import flow

Medium's importer reads a public URL and keeps your site as the canonical link.

1. Publish the draft to the site.
2. Open `GET /publications/{slug}/channels/medium/guide` or the Publications tab in the app.
3. Copy the canonical URL.
4. Go to `https://medium.com/p/import` and paste it.
5. Check the imported draft: title, images, code blocks.
6. Add the listed tags (Medium allows 5).
7. Publish on Medium.
8. Record the Medium URL: `POST /publications/{slug}/channels/medium/record {"url": "https://medium.com/@you/..."}`.
9. Optionally share to LinkedIn: `POST /publications/{slug}/channels/linkedin/share`. The default link target is
   the site; pass `"link_channel": "medium"` to link the Medium story once it is recorded.

Pages on `localhost` cannot be imported by Medium, so the local flow verifies the page only. A real import needs
a deployed, publicly reachable URL.

## Local end-to-end walk-through

```
./dev.sh                                   # API on http://127.0.0.1:8787, key dev-key
curl -s -X POST -H 'x-api-key: dev-key' -H 'content-type: application/json' \
  -d '{"topic":{"title":"..."}}' http://127.0.0.1:8787/drafts           # creates a draft (costs Bedrock money)
curl -s -X POST -H 'x-api-key: dev-key' http://127.0.0.1:8787/drafts/{id}/approve
curl -s -X POST -H 'x-api-key: dev-key' http://127.0.0.1:8787/drafts/{id}/publish
open http://127.0.0.1:8787/p/{slug}
```

## Known limits

- LinkedIn double-post: the share writes a `sharing_at` marker, refuses a second share for 60 seconds, and clears the
  marker on failure. S3 read-then-write is not atomic, so two truly simultaneous shares could both pass. For a
  single owner this risk is accepted. After a successful post the record is saved with one retry; if that also
  fails, the draft-level `post_urn` guard still blocks a second post.
- Slug and image routes are public by design. Only publications whose `site` channel is `published` are served.

## Medium caveat

Medium no longer issues API integration tokens. If you already hold one, set `MEDIUM_TOKEN` in `.env` and
`/medium/publish` creates the post through the API (default `draft`, with `canonicalUrl` set to the site page
when the draft has a publication). Otherwise it returns an export bundle (HTML, markdown, image links, and the
canonical URL). Publish it in Medium's editor, or use the import flow above, then record the story URL.
Sharing to LinkedIn links the site by default; linking Medium needs its URL recorded first.

## Setup

1. `cp .env.example .env` and fill it in (`.env` is git-ignored; a ready-made copy already exists).
2. `python scripts/estimate_cost.py` to review projected costs.
3. `scripts/deploy.sh` builds, deploys with the `.env` settings, stores `MEDIUM_TOKEN` if set, and prints the API URL.
4. `python scripts/push_secrets.py --print-key` shows the generated API key to send as `x-api-key`.
5. LinkedIn: set `LINKEDIN_CLIENT_ID` / `LINKEDIN_CLIENT_SECRET`, then `python scripts/linkedin_auth.py`.
   Tokens last about 60 days; re-run when sharing returns 401.

Before the first run, enable access to the Claude models and Stable Image models in the Bedrock console. Claude
is billed through AWS Marketplace, so the first invocation may need an identity with Marketplace subscribe rights.
Requires the AWS SAM CLI and Python 3.13.
