# LTX video-agent operator runbook

## Flutter workspace build

The hosted workspace needs only the Cloudflare Access-protected service URL. It must not contain an Access service token, Telegram token, YouTube OAuth value, API key, or any other credential.

```sh
flutter build web --release --base-href "/PersonalSite/" \
  --dart-define=MEDIUM_AGENT_URL= \
  --dart-define=LTX_VIDEO_AGENT_URL=https://video-agent.example.com
```

Set `LTX_VIDEO_AGENT_URL` as a GitHub Actions repository variable when deploying GitHub Pages. An empty value builds the workspace with the explicit unavailable-service state.

## Preconditions and diagnostics

The service is a Mac-local process. Keep its data in `~/Library/Application Support/LTXVideoAgent` or another private local directory. It requires Python 3.13, `ffmpeg`, `ffprobe`, Cloudflare Access JWKS, disk space beyond the configured reserve, and a deliberately installed LTX runtime/model for rendering.

```sh
backend/ltx_video_agent/.venv/bin/python backend/ltx_video_agent/scripts/diagnose.py --json
```

The diagnostic does not install, download, authenticate, render, or publish. Missing MPS, models, runtime, authorization, or tunnel configuration are limitations, not instructions to install anything automatically.

## Required configuration

Copy `backend/ltx_video_agent/.env.example` to `backend/ltx_video_agent/.env`, run `chmod 600 backend/ltx_video_agent/.env`, and keep it untracked. The service loads `.env` from its configured working directory, and the launchd template sets `WorkingDirectory` to the service directory. Environment variables supplied directly by launchd are also supported.

| Variable | Requirement |
| --- | --- |
| `LTX_VIDEO_ALLOWED_ORIGIN` | Exact private workspace origin, never `*` |
| `LTX_VIDEO_ACCESS_AUDIENCE` | Cloudflare Access application audience/AUD tag |
| `LTX_VIDEO_ACCESS_EMAIL` | Single owner email address |
| `LTX_VIDEO_ACCESS_JWKS_JSON` | Fallback only. Prefer Keychain `com.revathsankar.ltx-video-agent` / `access_jwks_json` |
| `LTX_VIDEO_DATA_ROOT` | Private local SQLite/media/checkpoint root |
| `LTX_VIDEO_DISK_RESERVE_BYTES` | Free bytes retained before media is accepted |
| `LTX_VIDEO_MODEL_PATH`, `LTX_VIDEO_RUNTIME_PATH` | Existing local artifacts selected by the owner |
| `LTX_VIDEO_LTX_AUTHORIZED` | `true` only after the owner has authorized the configured local runtime/model |
| `LTX_VIDEO_TELEGRAM_ENABLED` | Optional explicit opt-in; `false` by default |
| `LTX_VIDEO_TELEGRAM_BOT_TOKEN`, `LTX_VIDEO_TELEGRAM_CHAT_ID` | Required only when Telegram is enabled. Prefer Keychain accounts `telegram_bot_token` and `telegram_chat_id` in `com.revathsankar.ltx-video-agent` |

The process refuses all bind hosts except `127.0.0.1`. It validates Access JWT expiry, signature, key id, audience, and exact email for every API, asset, and output request.

## Scene plans, queueing, and recovery

A short job renders one clip. A long job stays unclaimable until the owner saves an editable JSON array of non-empty scene prompts and starts it. The worker stores each long-form scene checkpoint and renders serially. It assembles only validated scene outputs.

The service supervises its one worker in-process for its full loopback-service lifetime. At shutdown it terminates an active local LTX subprocess, durably requeues the interrupted job, and waits for the worker before closing its SQLite checkpointer. Health reports the live worker and render-readiness state. SQLite has one transactional active claim. A worker lease that expires is recovered to the queue. If authorization, runtime/model, MPS, or disk reserve is unavailable, the claimed job gets a durable failed reason without invoking LTX. The first retryable renderer or FFmpeg failure receives one automatic retry. The second retryable failure is terminal until the owner submits a non-empty comment with a manual retry. The start endpoint only starts the initial planned long-form job and cannot requeue terminal or review-ready work. Denials also require a comment. A commented manual retry creates a distinct immutable attempt. Job events, delivery records, and job-version snapshots retain the attempt they describe; operators must not alter the SQLite database directly.

Every successful render retains `media/<job UUID>/attempt-####/manual-publish/` with `video.mp4`, `scene-plan.json`, `metadata.json`, and `checksums.sha256`. This package is the default delivery path.

## Review, Telegram, and YouTube delivery

Telegram sends only a completion/review URL. It remains disabled unless the owner explicitly sets `LTX_VIDEO_TELEGRAM_ENABLED=true` and provides a bot token plus destination chat ID in Keychain (preferred) or private service configuration. It has no approve, deny, retry, upload, or publish commands.

The owner reviews in the authenticated web workspace. `POST /v1/jobs/<id>/deliver` works only after an explicit web approval and accepts only `private` or `unlisted`. It records durable attempted/result events. Without an owner-configured OAuth client, leave the video in its manual-publish package. The owner must complete YouTube OAuth setup independently and store any token only in Keychain/environment configuration. This repository does not initiate browser login, upload, or publish during normal development or test runs.

## Cloudflare and launchd lifecycle

Create the Cloudflare Tunnel and Access application manually. Use the placeholder config in `backend/ltx_video_agent/deploy/` as a shape only, and point the origin at `http://127.0.0.1:8790`. Restrict Access to the configured owner email. Never commit tunnel credentials, filled config, Access client secrets, certificates, or JWKS.

Copy the launchd example to `~/Library/LaunchAgents/`, replace placeholders outside Git, validate with `plutil -lint`, then `launchctl bootstrap gui/$(id -u)` and `launchctl kickstart -k`. Upgrade/roll back with `bootout` and a replacement/restored virtualenv/plist. Do not delete SQLite state or media during either operation.

## Conditional real LTX smoke procedure

1. Run the diagnostic.
2. Stop if `render_available` is false. Record the report and resolve prerequisites outside this repository.
3. Only if it is true, meaning an already-installed authorized runtime/model, MPS, and disk headroom were found, run:

   ```sh
   backend/ltx_video_agent/.venv/bin/python backend/ltx_video_agent/scripts/smoke_ltx.py --report-only-on-failure
   ```

4. The smoke render remains local. It must not download artifacts, accept terms, authenticate an account, send Telegram, upload, or publish.
