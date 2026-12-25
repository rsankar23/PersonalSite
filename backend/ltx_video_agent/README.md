# LTX video-agent local service

This is a separate, loopback-only companion process for the private Flutter workspace. It persists job metadata, immutable history, and reference media on the Mac. It does **not** download LTX, generate a video, send Telegram, authenticate YouTube, upload, publish, or create Cloudflare resources.

## Local setup

Use Python 3.13. No LTX package or weights are installed by this command.

```sh
cd backend/ltx_video_agent
python3 -m venv .venv
.venv/bin/pip install -e '.[dev]'
.venv/bin/python -m pytest
.venv/bin/python scripts/diagnose.py --json
```

Copy `.env.example` to an untracked location and export only these variables: `LTX_VIDEO_ALLOWED_ORIGIN`, `LTX_VIDEO_ACCESS_AUDIENCE`, `LTX_VIDEO_ACCESS_EMAIL`, `LTX_VIDEO_PORT`, `LTX_VIDEO_DATA_ROOT`, `LTX_VIDEO_DISK_RESERVE_BYTES`, `LTX_VIDEO_MODEL_PATH`, and `LTX_VIDEO_RUNTIME_PATH`. The accepted bind host is fixed to `127.0.0.1`; `0.0.0.0` is rejected. `LTX_VIDEO_ALLOWED_ORIGIN` must be one exact origin, never `*`.

Cloudflare's Access JWKS is required. Store it in Keychain first, with environment fallback only for unattended use:

```sh
security add-generic-password -U -s com.revathsankar.ltx-video-agent \
  -a access_jwks_json -w '__CLOUDFLARE_ACCESS_JWKS_JSON__'
# Fallback, never commit or print it:
export LTX_VIDEO_ACCESS_JWKS_JSON='{"keys":[...]}'
```

Launch after the required values are configured:

```sh
ltx-video-agent
# Listens only on http://127.0.0.1:8790
```

Every `/v1` route, including health and assets, requires a valid `Cf-Access-Jwt-Assertion`. The assertion must have the configured Access audience, exact configured email, expiry, known JWKS key id, and valid RSA signature. Secrets are not emitted by configuration or diagnostic responses.

## API behavior

The versioned API has authenticated health/configuration, `jobs` listing/detail/history, multipart job creation with `references`, scene-plan updates, `start`, review actions (`approve`, `deny`, `retry`), and authenticated asset streaming. Lifecycle data contains only persisted labels, stages, timestamps, and immutable events. It has no fabricated percent progress. The SQLite claim operation allows one `generating` job at a time. A retry action is allowed once.

Reference media remains under `LTX_VIDEO_DATA_ROOT/media/<job UUID>/`. Names must be plain and unique, MIME must match file magic, videos pass `ffprobe`, uploads have count/size limits, and a configured free-disk reserve must remain before files are accepted.

## Cloudflare Tunnel and Access, manual only

1. Install and authenticate `cloudflared` yourself. This repository does not do either.
2. Create a named Tunnel and a private hostname. Point its service at `http://127.0.0.1:8790`; use `deploy/cloudflared-config.yml.example` only after replacing every placeholder outside Git.
3. Create a Cloudflare Access self-hosted application for that hostname. Set its application audience/AUD tag to `LTX_VIDEO_ACCESS_AUDIENCE`.
4. Add an Access policy that allows only `LTX_VIDEO_ACCESS_EMAIL`. Do not use an Everyone, bypass, service-token-only, or wildcard email policy for this personal workspace.
5. Obtain the Access JWKS from the Access team certs endpoint manually and save its public JSON with the Keychain command above. Rotate it when Cloudflare rotates signing keys.
6. Set `LTX_VIDEO_ALLOWED_ORIGIN` to the exact origin that hosts the Flutter workspace. Configure the Flutter `LTX_VIDEO_AGENT_URL` with the protected Tunnel URL. This service never needs an Access client secret compiled into Flutter.

## launchd operations

Copy the plist template, replace all `__PLACEHOLDER__` values locally, then validate and load it:

```sh
plutil -lint ~/Library/LaunchAgents/com.revathsankar.ltx-video-agent.plist
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.revathsankar.ltx-video-agent.plist
launchctl kickstart -k gui/$(id -u)/com.revathsankar.ltx-video-agent
launchctl print gui/$(id -u)/com.revathsankar.ltx-video-agent
```

Logs are the two paths selected in the local plist. Upgrade by `launchctl bootout gui/$(id -u)/com.revathsankar.ltx-video-agent`, installing dependencies into a new local virtualenv, replacing the local plist, then bootstrapping it. Roll back by booting out the new job, restoring the previous virtualenv/plist, and bootstrapping it. Keep SQLite and media directories outside the release directory; do not delete them during an upgrade.

## Deliberate LTX installation gate

Run the diagnostic before a manual LTX install. It reports arm64/MPS, ffmpeg/ffprobe, free disk versus reserve, configured paths, Keychain/config readiness, and why rendering cannot start. Do not accept model terms, download weights, or run a render until you have deliberately selected a supported local runtime, accepted its terms, confirmed enough free disk after `LTX_VIDEO_DISK_RESERVE_BYTES`, and placed its paths in local configuration. The diagnostic is report-only.

## Safety boundary

No credentials, tokens, model weights, SQLite files, videos, diagnostics, or logs belong in Git. This foundation has no Telegram sender, YouTube OAuth client, upload, or publishing code. Those effects require later explicit approval and separate implementation.
