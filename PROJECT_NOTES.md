# AzuraCast Live Radio POC — Project Notes

Final handoff notes, 2026-12-29. Original plan: `build_setup.md` in this folder.
Project files live in this folder (`/Users/ranjith/Developer/Azurecast_broadcast_testing`). The original `build_setup.md` suggested `~/radio-poc`; the project was moved here on request.

## Status

**Verified working and stopped cleanly.** Live Web DJ microphone audio from the
M1 Mac flowed through local AzuraCast → Serveo SSH tunnel → public AAC stream and
played on the user's Android Media3 ExoPlayer app. Nothing is currently running:
tunnel stopped, `docker compose down` executed (named volumes/station data kept).

## Stable URLs (when `start-poc.sh` is running)

- Web DJ (Chrome on the Mac):
  https://ranjith-radio-poc.serveousercontent.com/public/demo_broadcast_room/dj
- AAC stream (Android):
  https://ranjith-radio-poc.serveousercontent.com/listen/demo_broadcast_room/radio.aac
- Now playing API:
  https://ranjith-radio-poc.serveousercontent.com/api/nowplaying/demo_broadcast_room

First browser visit shows a Serveo free-tier warning page — click **Continue to Site**
once. The URL is stable across tunnel reconnects and script restarts (verified).

## Architecture

- Mac M1, Docker Desktop, single container `azuracast`
  (`ghcr.io/azuracast/azuracast:stable`, arm64).
- Port mapping `127.0.0.1:8080:80`; never used `/var/azuracast` on the host or
  AzuraCast's `docker.sh`; Docker Compose only.
- Station: short code `demo_broadcast_room`, backend Liquidsoap, frontend Icecast.
- Mounts: `/radio.aac` (AAC 64 kbps, default) and `/radio.mp3` (192 kbps, still
  present, unused). Web Proxy for Radio and Public Pages enabled. No AutoDJ media
  (empty media library), so offline fallback is AzuraCast's built-in `error.mp3`.
- Tunnel: Serveo SSH reverse tunnel with a dedicated registered key
  (`~/.ssh/serveo_radio`) and requested subdomain `ranjith-radio-poc`.

## Problems found and fixes

1. **Cloudflare Quick Tunnel was unsuitable for live streaming.**
   Measured chunked GET responses being buffered and arriving only in 128–256 KB
   bursts or stalling. This caused Android ExoPlayer to keep reconnecting and Web DJ
   uploads to stall. Replaced with Serveo SSH tunnel (`start-poc.sh`),
   which streams chunks smoothly in both directions. Localhost.run and Pinggy were
   also tested and rejected (domain rotation/throttling / 60-minute expiry).
2. **Liquidsoap 30-second silence/source timeout dropped the Web DJ.**
   `input.harbor` defaults to `timeout = 30.0`; AzuraCast does not expose this
   setting. Log showed `Timed out after waiting for 30.00 sec.`, after which the
   stream switched to the `error.mp3` fallback jingle (what the user heard as the
   "advertisement"). Fix: `patches/ConfigWriter.php` (copy of AzuraCast's
   `App\Radio\Backend\Liquidsoap\ConfigWriter`) adds `'timeout = 86400.0'` to the
   harbor params; `docker-compose.yml` bind-mounts it read-only into the container.
   Verified generated `liquidsoap.liq` line contains `input.harbor(..., timeout =
   86400.0, buffer = 5.00, max = 10.00)`.
3. **Android ExoPlayer robustness.** `android/RadioPlayer.kt` updated to
   use longer connect/read timeouts (15 s / 30 s), send header
   `serveo-skip-browser-warning: true`, and retry forever on playback errors.

## Files

- `docker-compose.yml` — AzuraCast service, port mapping, named volumes,
  bind-mounted patched `ConfigWriter.php`.
- `patches/ConfigWriter.php` — patched Liquidsoap config writer (removes
  30 s timeout).
- `start-poc.sh` — starts Docker/AzuraCast, waits for `/api/status`,
  starts auto-reconnecting Serveo tunnel on the stable subdomain, keeps Mac awake
  with `caffeinate`, prints URLs. Handles Ctrl+C/TERM cleanly.
- `.env` — `COMPOSE_PROJECT_NAME=azuracast`.
- `azuracast.env` — `APPLICATION_ENV=production`,
  `MYSQL_RANDOM_ROOT_PASSWORD=yes` (required for MariaDB first-boot init).
- `README.md` — run instructions and full notes.
- `android/RadioPlayer.kt` — Media3 ExoPlayer reference wrapper.
- `android/README.md` — Media3 `1.11.2` dependency, INTERNET permission,
  usage; buildable Android project not created in this POC.
- `~/.ssh/serveo_radio` / `serveo_radio.pub` — Serveo tunnel SSH key pair; the public
  key is registered in the user's Serveo console (free account, login via Google or
  GitHub). Fingerprint `SHA256:xNk2f/iS9qGyEnN+hbfzPafKbXgydkecgUql5O2gHOE`.

## Human-only setup already completed

- AzuraCast super-admin account and DJ account created by the user in the web UI
  (`ranjith_streaming`); no passwords were captured or stored by the assistant.
- Station configured in AzuraCast UI.
- Serveo SSH public key registered by the user in <https://console.serveo.net/ssh/keys>.

## Start / stop

Start (starts Docker Desktop if needed, brings up stack, starts tunnel, prints URLs):

```bash
cd /Users/ranjith/Developer/Azurecast_broadcast_testing
./start-poc.sh
```

Stop tunnel without stopping stack: Ctrl+C in the script window, or
`kill $(cat .start-poc.pid)`.

Stop stack without deleting station data:

```bash
cd /Users/ranjith/Developer/Azurecast_broadcast_testing
docker compose down      # never add -v
```

Full reset would require deleting Docker named volumes; not needed for normal use.

## Verification performed

- `curl /api/status` returns 200 through local port and Serveo tunnel.
- While live: `/api/nowplaying/demo_broadcast_room` showed `is_live: true`, streamer
  `ranjith_streaming`, `live_fallback` switched to `input_streamer`; stream through
  tunnel returned HTTP 200 `audio/aac`, 64 kbps, decoded to non-silent audio with
  speech-like RMS variation.
- Chunked PUT upload test through Serveo confirmed request body streams in real time
  (needed for Web DJ source upload).
- User confirmed live mic audio works on the Android app after switching to the
  Serveo URL and updated player configuration.
- Tunnel URL remained identical after stopping and restarting `start-poc.sh`.

## Notes / cleanup

- `cloudflared` is no longer used (Homebrew install may remain on the Mac).
- Media3 current stable at time of POC: `androidx.media3:media3-exoplayer:1.11.2`.
- `.start-poc.out`, `.serveo.log`, `.start-poc.pid` are runtime artifacts
  (gitignored) and are removed when stopped.
