# Code Summary

All 14 plan items are implemented and checked off in `04-plan.md`. No `code-review.json` existed in the run directory, so there were no review findings to address first.

## What was implemented

### Backend (`backend/medium_agent`)
- `config.py`: `PUBLIC_BASE_URL`. `drafting.py`: `_PLACEHOLDER` renamed to public `PLACEHOLDER_RE`.
- `sanitize.py` (new): stdlib `HTMLParser` allow-list sanitiser (tags, attributes, scheme checks after stripping control characters, balanced output).
- `channels.py` (new): `Channel` dataclass, registry, lazy `"module:attr"` hooks. Registers `site` (0), `medium` (10), `linkedin` (20). Imports none of `medium`, `linkedin`, `drafting`, `llm`.
- `publications.py` (new): slug, storage, self-healing `_read_index()`, `publish()` (idempotent, image copy with magic-byte and size checks, de-duplication by content hash, alias rewrite, subtitle rule, legacy channel seeding, draft pointer under the BUSY guard), `update_channel`, `public_markdown`, `body_html`, view builders (`list_item`, `detail`, `list_view`, `owner_view`), `sync_draft`.
- `site.py` (new): `render_article_html` (OpenGraph, Twitter, JSON-LD with `<>&` and U+2028/9 escaping, inline CSS only, footer "Also on" for https channel URLs).
- `medium.py`: sanitised `to_html`, `validate_url`, `import_guide`, `sync_draft`; `build_export` and `publish_via_api` take `pub`/`site_url` and send `canonicalUrl`.
- `linkedin.py`: `draft_commentary(..., pub=)`, `share(..., article=)`, `share_publication` (link-channel rules, double-post guards, 60 s `sharing_at` marker cleared on failure, published record written right after the API call with one retry), `sync_draft`.
- `handlers/public.py` (new): four allow-listed GET/HEAD routes, uniform 404, headers per design, `base_url()`.
- `handlers/api.py`: public dispatch before the key check, `_BASE_URL` ContextVar, routes `publish`, channel `guide`/`record`/`share`, legacy Medium and LinkedIn routes mirror to and read from the publication.
- `scripts/dev_server.py` (base64 and header passthrough, `domainName`), `template.yaml` (`PublicBaseUrl`), `scripts/deploy.sh`, `.env.example`, `.env` (guarded append, file not read), `README.md`.

### Frontend
- `flutter pub add http flutter_markdown_plus` resolved to `http ^1.6.0` and `flutter_markdown_plus ^1.0.12`.
- `lib/data/publication.dart` (pure Dart models, defensive parsing, `withChannel`), `lib/data/publications_client.dart` (15 s timeout, exact error messages, key passed per call, `bust` cache-buster).
- `lib/workspace/publications_page.dart`: list and detail layouts, loading/error/empty/not-configured states, stale-response guard, markdown reader (backend-origin images only, http/https links only), Channels panel with Site, Medium (steps, record URL) and LinkedIn (link target, commentary, confirmation dialog) blocks, in-memory owner key card.
- `Routes.publications` and nav item, `main.dart` route, `WorkspaceState` owner key (cleared on sign-out).

## Deviations from the design

- **Android permission not added.** Addendum B (owner removed the Android platform) supersedes Addendum A item 13 and the plan's `AndroidManifest.xml` line. No Android file was touched. The final report note about the `INTERNET` permission therefore does not apply.
- **`GET /public/publications` returns `{"publications": [...]}`.** The design did not fix the top-level shape. An object leaves room for more fields. The Dart parser accepts both a bare list and this object.
- **`owner_view(pub, base_url)` takes the base URL**, not the page URL. Hooks (`guide`, `share`) and `medium.build_export`/`publish_via_api` take the page URL (`site_url`) as designed. `publications.site_url()` and `base_of()` convert between them.
- **Pinned Medium export and API publish skip the draft status check** when a publication exists, because the pinned content was approved at publish time and stays valid after the draft is revised.
- **Placeholder rewrite pads with blank lines** (`\n\n{{image:X}}\n\n`). The existing whole-line regex consumes surrounding newlines, which would otherwise merge an image into the neighbouring paragraph.
- **Sanitiser output for `<img>`** is `<img src alt loading>` where the `markdown` package emits `<img alt src />`. Content is the same; only attribute order and the void form differ.
- **Frontend keeps a per-slug detail cache** so an owner-action merge is not overwritten by a cached public GET when the user re-selects a publication. Refresh clears it.
- **Plan said `dart run <script>`**; outside the package that cannot resolve `package:` imports, so the checks ran as `dart --packages=.dart_tool/package_config.json <script>` (the plan's stated fallback).
- Nothing else in the design was substituted: no new backend dependency, `http` and `flutter_markdown_plus` as locked.

## Tests Run

Backend smoke tests lived in `/tmp/pub_smoke` (outside the repo, deleted afterwards, as the plan requires) and stubbed `net.request`, `llm.*` and `api._invoke_worker`. No Bedrock, LinkedIn or Medium call was made. Test counts: sanitize 7, channels 4, publications 14, site 6, hooks 13, public 7, api 17.

Final run, in order:

```
$ "$PY" -m compileall -q "$BE/src" "$BE/scripts"
exit=0

$ cd /tmp/pub_smoke && PYTHONPATH="$BE/src" "$PY" -m unittest discover
Ran 68 tests in 0.159s
OK

$ curl checks against `DEV_PORT=8799 LOCAL_DATA_DIR=/tmp/pub_dev scripts/dev_server.py`
POST /drafts/{id}/publish (x-api-key)     -> 201 first run, 200 on repeat
GET  /public/publications                 -> 200, lists the seeded publication
GET  /p/{slug}                            -> 200 text/html; charset=utf-8, Content-Security-Policy present
GET  /p/{slug}/images/{id} | file -       -> PNG image data, 1 x 1, 8-bit/color RGBA
GET  /public/publications, Origin http://localhost:8080
                                          -> Access-Control-Allow-Origin: http://localhost:8080
GET  /p/..%2f..%2fetc%2fpasswd            -> 404
GET  /files/../../etc/passwd              -> 404
GET  /drafts (no key)                     -> 401
POST /drafts/{id}/publish (no key)        -> 401

$ bash -n scripts/deploy.sh               -> ok
$ cfn-lint template.yaml (temp venv)      -> no output, exit 0
$ grep -c '^PUBLIC_BASE_URL=' .env        -> 1

$ flutter analyze
No issues found!

$ flutter build web --release --dart-define=MEDIUM_AGENT_URL=http://127.0.0.1:8799
✓ Built build/web
$ flutter build web --release
✓ Built build/web

$ dart --packages=.dart_tool/package_config.json /tmp/pub_smoke/parse_check.dart
parse_check OK          (exit 0)

$ dart --packages=.dart_tool/package_config.json /tmp/pub_smoke/owner_flow.dart
owner_flow OK           (exit 0)
```

`parse_check.dart` parsed the live list and detail JSON, wrong-type fixtures, an item without a slug, a `javascript:` URL, and every client error message through `MockClient`. `owner_flow.dart` ran against the live dev server: `recordChannelUrl` with a wrong key gave "The API key was rejected."; a non-Medium host gave a 400; with key `dev-key` the Medium record returned `published`; `list(bust: true)` then showed Medium `published` with the URL; `shareChannel` to LinkedIn gave 412 "LinkedIn is not connected..." (no network call) and the channel stayed `pending`.

Cleanup: dev server on port 8799 stopped; `/tmp/pub_dev`, `/tmp/cfnlint` and `/tmp/pub_smoke` deleted. The user's `.local`, `.venv`, `.env` contents and `build/` were not touched (`.env` was appended to only).

## Not verified

Flutter visual rendering in Chrome, the real Lambda Function URL `isBase64Encoded` handling and CORS, real S3, Medium's importer, and LinkedIn's Posts API were not exercised. The Android build does not apply (platform removed).
