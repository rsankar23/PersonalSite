# LTX video-agent operator runbook

## Preconditions

The service is a Mac-local process only. Keep its application data at `~/Library/Application Support/LTXVideoAgent` or another private local directory. It requires Python 3.13, `ffmpeg`, `ffprobe`, a Cloudflare Access JWT JWKS, and enough free disk after the configured reserve. Run:

```sh
backend/ltx_video_agent/.venv/bin/python backend/ltx_video_agent/scripts/diagnose.py --json
```

Missing models, a missing runtime, missing MPS, or a missing tunnel are reported limitations, not reasons to run an installer automatically.

## Required configuration

| Variable | Requirement |
| --- | --- |
| `LTX_VIDEO_ALLOWED_ORIGIN` | Exact private workspace origin, never `*` |
| `LTX_VIDEO_ACCESS_AUDIENCE` | Cloudflare Access application audience/AUD tag |
| `LTX_VIDEO_ACCESS_EMAIL` | One allowed owner email address |
| `LTX_VIDEO_ACCESS_JWKS_JSON` | Fallback only. Prefer Keychain account `access_jwks_json` in service `com.revathsankar.ltx-video-agent` |
| `LTX_VIDEO_PORT` | Local port, defaults to `8790` |
| `LTX_VIDEO_DATA_ROOT` | Private local state/media root |
| `LTX_VIDEO_DISK_RESERVE_BYTES` | Free bytes preserved before accepting a job's media |
| `LTX_VIDEO_MODEL_PATH`, `LTX_VIDEO_RUNTIME_PATH` | Deliberately installed local artifact locations only |

The process refuses any bind host except `127.0.0.1`. It checks Access JWT expiry, signature, key id, audience, and exact email before each API or asset request.

## Cloudflare setup

Create the Tunnel and Access application manually. Use the placeholder config in `backend/ltx_video_agent/deploy/` as a shape only. The tunnel origin must be `http://127.0.0.1:8790`. Configure an Access application policy for the single owner email and use its audience in local configuration. Copy the public Access JWKS into Keychain. Never commit tunnel credentials, Access client secrets, certificates, or a filled tunnel config.

## launchd lifecycle

1. Expand the example plist in `backend/ltx_video_agent/deploy/` only in `~/Library/LaunchAgents/`.
2. Check it with `plutil -lint`.
3. Use `launchctl bootstrap gui/$(id -u) ...` and `launchctl kickstart -k ...`.
4. Inspect with `launchctl print`; inspect the configured stdout and stderr logs.
5. Upgrade with `bootout`, a fresh service virtual environment, local plist replacement, then `bootstrap`.
6. Roll back with `bootout`, restored prior virtualenv/plist, and `bootstrap`. Never remove the state/media root as part of a rollback.

## Effect policy

This repository does not invoke LTX, download model files, create Cloudflare resources, send Telegram, authenticate YouTube, upload, or publish. A later component must require explicit owner approval before any external or publishing action.
