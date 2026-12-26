# LTX video-agent local service

This separate, loopback-only companion process supports the private Flutter workspace. It keeps SQLite state, immutable events/version snapshots, checkpoints, and media under a local data root. It never downloads LTX artifacts, accepts model terms, creates Cloudflare resources, or performs an external action during setup or tests.

## Setup and diagnostics

Use Python 3.13. The installation below installs only this service and its test dependencies, never LTX or model weights.

```sh
cd backend/ltx_video_agent
python3 -m venv .venv
.venv/bin/pip install -e '.[dev]'
.venv/bin/python -m pytest
.venv/bin/python scripts/diagnose.py --json
```

Copy `.env.example` to `backend/ltx_video_agent/.env`, keep that private file out of Git, and run `chmod 600 backend/ltx_video_agent/.env`. `Settings` loads that `.env` from the service working directory, which the launchd template sets to the service directory. Configure `LTX_VIDEO_ALLOWED_ORIGIN`, `LTX_VIDEO_ACCESS_AUDIENCE`, `LTX_VIDEO_ACCESS_EMAIL`, `LTX_VIDEO_DATA_ROOT`, `LTX_VIDEO_DISK_RESERVE_BYTES`, `LTX_VIDEO_MODEL_PATH`, `LTX_VIDEO_RUNTIME_PATH`, and `LTX_VIDEO_LTX_AUTHORIZED`. The bind host is fixed to `127.0.0.1`; wildcard origins and non-loopback binds are rejected. `LTX_VIDEO_LTX_AUTHORIZED=true` means the owner has independently installed and accepted the terms for the configured local runtime and model. It does not install or authorize anything.

Cloudflare Access JWKS is required. Prefer Keychain account `access_jwks_json` in service `com.revathsankar.ltx-video-agent`; `LTX_VIDEO_ACCESS_JWKS_JSON` is an unattended-process fallback. Every `/v1` route, including output and assets, requires a valid Access JWT with the configured audience, exact owner email, expiry, key id, and RSA signature. Secrets are never returned in diagnostics or configuration.

## Job workflow and recovery

The worker is supervised in the same loopback service process and starts with the FastAPI lifespan. It cooperatively terminates an active local LTX subprocess, durably requeues the interrupted job, and waits for the worker before closing its SQLite checkpointer. Health reports actual worker supervision and render-prerequisite state; `ready` requires both. The worker uses a LangGraph `StateGraph` with a SQLite checkpointer in the same data root as service state. It claims exactly one queued job transactionally and records every job transition and version before rendering, assembly, notification, or delivery. If authorization, runtime/model, MPS, or disk-reserve prerequisites are absent, it records the durable failed reason rather than invoking the runtime.

- A short job renders one clip, validates/assembles it, creates a manual-publish package, and enters `awaiting_review`.
- A long job remains unclaimable until its owner saves an editable JSON array scene plan and starts it. Scenes render in persisted serial order. A restart resumes completed scene records rather than generating them again.
- An expired worker lease returns the interrupted job to the queue. A retryable local rendering or assembly failure receives exactly one automatic retry. A second retryable failure is terminal (`failed`) until the owner submits a non-empty comment with a manual retry. The start route only starts an initial planned long-form job; it cannot requeue reviewed, cancelled, or failed work.
- Denial also requires a non-empty comment. A commented manual retry creates a new immutable render attempt under `media/<job UUID>/attempt-####/`; prior output and manual-publish packages remain intact. Events, delivery records, and version snapshots carry the attempt they describe. Status uses named persisted stages, not simulated percentages.

The worker only invokes a configured existing runtime path and model path. `LtxRunner` validates output and never fetches artifacts or fabricates a video. `FfmpegAssembler` uses argument lists rather than shell strings, probes assembled output, and writes `media/<job UUID>/attempt-####/manual-publish/` containing `video.mp4`, `scene-plan.json`, `metadata.json`, and `checksums.sha256`.

## Review, Telegram, and delivery

Telegram is notification-only. It is disabled by default. To opt in, set `LTX_VIDEO_TELEGRAM_ENABLED=true` and provide `telegram_bot_token` and `telegram_chat_id` in Keychain service `com.revathsankar.ltx-video-agent` (preferred), or `LTX_VIDEO_TELEGRAM_BOT_TOKEN` and `LTX_VIDEO_TELEGRAM_CHAT_ID` in the private `.env`/launchd environment. A completed job sends only its web review URL. Telegram has no approve, deny, retry, OAuth, upload, or publishing action.

The owner must explicitly approve a review-ready job in the authenticated web workspace before calling `POST /v1/jobs/<job UUID>/deliver`. The delivery request accepts only `private` or `unlisted` visibility. It records durable attempt/result events. Without an injected, owner-configured YouTube OAuth client, the service returns the existing manual-publish package instead. The repository supplies no OAuth login flow and does not use any token except one independently placed in Keychain/environment configuration for an owner-operated delivery process.

## Cloudflare and launchd, manual only

Install/authenticate `cloudflared` and create its tunnel and Access application yourself. Point its service to `http://127.0.0.1:8790`; use `deploy/cloudflared-config.yml.example` only after filling placeholders outside Git. Add an Access policy limited to `LTX_VIDEO_ACCESS_EMAIL`, save public JWKS in Keychain, and set the Flutter `LTX_VIDEO_AGENT_URL` to the protected URL. No browser-compilable secret is needed.

For launchd, copy the plist example to `~/Library/LaunchAgents/`, replace placeholders locally, then run `plutil -lint`, `launchctl bootstrap gui/$(id -u)`, and `launchctl kickstart -k`. Upgrade or roll back by booting out and replacing the virtualenv/plist. Keep the SQLite/media root and diagnostics outside the release directory.

## Conditional real LTX smoke test

First run `scripts/diagnose.py --json`. Only when it reports `render_available: true`, which requires MPS, disk headroom, an existing runtime/model, configuration, and `LTX_VIDEO_LTX_AUTHORIZED=true`, the owner may run:

```sh
.venv/bin/python scripts/smoke_ltx.py --report-only-on-failure
```

When any prerequisite is missing, the smoke command reports `not_run` and exits without downloading, authenticating, or invoking a model. It writes local diagnostic media only after all prerequisites are met.
