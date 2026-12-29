# build_setup.md: AzuraCast live radio POC on an M1 Mac

## Context and motive (read this first)

I am testing **AzuraCast** for online radio streaming. This is a proof of concept running on my own laptop, an **M1 MacBook**.

What I want to build and prove:

1. AzuraCast runs locally on the MacBook.
2. I broadcast live using AzuraCast's **built-in Web DJ**, with no separate broadcasting software.
3. The broadcast is exposed at a **streamable public URL**.
4. I can open that URL on **other devices**, including my Android app, and hear the live audio.

The test succeeds when I speak into the MacBook and hear it on another device that is not on my Wi-Fi. Favor the simplest setup that works. Reaching thousands of listeners may come later, but it is not part of this test.

## 0. Goal and fixed decisions

Build this loop: **Web DJ (Mac mic) → AzuraCast (Docker Desktop) → Cloudflare Quick Tunnel → Android app (Media3 ExoPlayer)**.

| Item | Value |
|---|---|
| Host | MacBook M1, Docker Desktop already installed, at least 4 GB RAM allocated |
| Local web port | 8080 |
| Station short code | `my_radio` |
| Stream | `/listen/my_radio/radio.aac`, AAC 64 kbps |
| Source | Live Web DJ only (no uploaded music) |
| Helper | `start-poc.sh` |

Out of scope: VM, relays, scaling, AutoDJ playlists, production hosting.

## 1. Rules for the coding agent

- Work in `~/radio-poc`. Do not use `/var/azuracast` or AzuraCast's `docker.sh`; this setup uses Docker Compose directly.
- Do not set `AZURACAST_HTTP_PORT`. The container listens on 80 and Compose maps it to 8080.
- Steps marked **HUMAN** need the web UI. Stop and ask the user to do them. Never invent or store passwords.
- If a UI label or command differs from this guide, check the current AzuraCast docs and report the difference.

## 2. Prerequisites

```bash
docker info >/dev/null && echo "Docker OK"
brew install cloudflared
# Quick Tunnels may fail if a cloudflared config file already exists
ls ~/.cloudflared/config.y*ml 2>/dev/null && echo "WARNING: rename this file"
```

## 3. Files

```bash
mkdir -p ~/radio-poc && cd ~/radio-poc
printf 'COMPOSE_PROJECT_NAME=azuracast\n' > .env
printf 'APPLICATION_ENV=production\n' > azuracast.env
```

`docker-compose.yml`:

```yaml
name: azuracast
services:
  web:
    container_name: azuracast
    image: ghcr.io/azuracast/azuracast:stable
    ports:
      - "127.0.0.1:8080:80"   # web UI, API, stream and Web DJ all use this
    env_file:
      - azuracast.env
      - .env
    volumes:
      - station_data:/var/azuracast/stations
      - backups:/var/azuracast/backups
      - db_data:/var/lib/mysql
      - www_uploads:/var/azuracast/storage/uploads
      - shoutcast2_install:/var/azuracast/storage/shoutcast2
      - stereo_tool_install:/var/azuracast/storage/stereo_tool
      - rsas_install:/var/azuracast/storage/rsas
      - geolite_install:/var/azuracast/storage/geoip
      - sftpgo_data:/var/azuracast/storage/sftpgo
      - acme:/var/azuracast/storage/acme
    restart: unless-stopped
    ulimits:
      nofile:
        soft: 65536
        hard: 65536

volumes:
  station_data: {}
  backups: {}
  db_data: {}
  www_uploads: {}
  shoutcast2_install: {}
  stereo_tool_install: {}
  rsas_install: {}
  geolite_install: {}
  sftpgo_data: {}
  acme: {}
```

`start-poc.sh`:

```bash
#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

PORT=8080
STATION=my_radio
MOUNT=radio.aac
LOG=.cloudflared.log

command -v cloudflared >/dev/null || { echo "Run: brew install cloudflared"; exit 1; }

if ! docker info >/dev/null 2>&1; then
  echo "Starting Docker Desktop..."
  open -a Docker
  for _ in $(seq 1 60); do docker info >/dev/null 2>&1 && break; sleep 2; done
  docker info >/dev/null 2>&1 || { echo "Docker did not start"; exit 1; }
fi

docker compose up -d

echo "Waiting for AzuraCast..."
ready=0
for _ in $(seq 1 150); do
  if curl -fsS -o /dev/null "http://127.0.0.1:$PORT/api/status"; then ready=1; break; fi
  sleep 2
done
[ "$ready" = 1 ] || { echo "AzuraCast not ready. See: docker compose logs web"; exit 1; }

cloudflared tunnel --no-autoupdate --url "http://127.0.0.1:$PORT" >"$LOG" 2>&1 &
CF_PID=$!
trap 'kill "$CF_PID" 2>/dev/null || true' EXIT

URL=""
for _ in $(seq 1 30); do
  URL=$(grep -Eo 'https://[a-z0-9-]+\.trycloudflare\.com' "$LOG" | grep -v '//api\.' | head -n 1 || true)
  [ -n "$URL" ] && break
  sleep 1
done
[ -n "$URL" ] || { echo "No tunnel URL. See $LOG"; exit 1; }

echo
echo "Web DJ (open on the Mac): $URL/public/$STATION/dj"
echo "AAC stream (Android):     $URL/listen/$STATION/$MOUNT"
echo "Now playing API:          $URL/api/nowplaying/$STATION"
echo
echo "Keep this window open and the lid up. Ctrl+C stops the tunnel."
caffeinate -dimsu -w "$CF_PID"
```

Then:

```bash
chmod +x start-poc.sh
docker compose up -d
```

The first start downloads the image and can take several minutes.

## 4. HUMAN: configure AzuraCast at http://localhost:8080

Finish this **before** opening a tunnel, so nobody else can claim the admin account.

1. Create the super-admin account with a strong, unique password. Turn on 2FA in your profile.
2. Create a station: name `My Radio`, short code `my_radio`, broadcasting **Icecast**, AutoDJ **Liquidsoap** (live input needs it).
3. In the station settings, enable **Streamers/DJs** and **Public Pages**.
4. Under **Streamers/DJs**, create one DJ account.
5. Under **Mount Points**, add `/radio.aac`: **Enable AutoDJ on this mount** (needed even for live only), format **AAC**, bitrate **64**, set as default. Remove `/radio.mp3`.
6. Under **Administration → System Settings**: turn **Use Web Proxy for Radio** on, keep **Prefer Browser URL** on, and keep **Always Use HTTPS** off.
7. Restart broadcasting for the station. Do not upload any media.

## 5. Run and go live

1. `./start-poc.sh`
2. **HUMAN:** open the printed **Web DJ** link, sign in with the DJ account, allow the microphone, start streaming, and turn the mic on.
3. Paste the printed **AAC stream** URL into the Android app.

Use headphones when monitoring to avoid feedback.

## 6. Acceptance tests (while live)

```bash
BASE=https://REPLACE.trycloudflare.com
curl -fsS "$BASE/api/status"
curl -fsS "$BASE/api/nowplaying/my_radio" | python3 -m json.tool | grep -E '"is_live"|"current"'
curl -sS --max-time 10 -D headers.txt -o sample.aac "$BASE/listen/my_radio/radio.aac" || true
cat headers.txt; ls -l sample.aac; afplay sample.aac
```

Pass when:

- The stream returns `200` with content type `audio/aac` or `audio/aacp`.
- `sample.aac` is larger than 50 KB and you can hear the mic.
- `is_live` is `true`.
- The Android phone plays it on mobile data.

## 7. Android client

Add `androidx.media3:media3-exoplayer` (current stable version) and the `INTERNET` permission.

```kotlin
val streamUrl = "https://REPLACE.trycloudflare.com/listen/my_radio/radio.aac"
val handler = Handler(Looper.getMainLooper())

val player = ExoPlayer.Builder(context).build().apply {
    setMediaItem(MediaItem.fromUri(streamUrl))
    addListener(object : Player.Listener {
        override fun onPlayerError(error: PlaybackException) {
            handler.postDelayed({ prepare(); play() }, 3000)
        }
    })
    prepare()
    play()
}
// When finished: handler.removeCallbacksAndMessages(null); player.release()
```

Make the URL editable in the app, because it changes each time the tunnel restarts. Background playback (`MediaSessionService`) is not part of this POC.

## 8. Limits and troubleshooting

- Quick Tunnels are for testing only: a new URL on every run, no uptime guarantee, and at most 200 requests in flight. Each listener holds one.
- The tunnel exposes the admin login too. Stop it when you are not testing.
- While no DJ is connected, expect silence or a fallback clip.
- Web DJ fails to connect: use the `https://` tunnel link and check steps 3 and 6.
- Port 8080 busy: `lsof -i :8080`.
- Stop everything: Ctrl+C, then `docker compose down`. Do not add `-v`; it deletes your station.
