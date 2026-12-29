#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

# Docker Desktop ships its CLI in ~/.docker/bin (or inside the app bundle),
# which is not always on PATH in non-login shells. Add it if needed.
if ! command -v docker >/dev/null 2>&1; then
  for dir in "$HOME/.docker/bin" "/Applications/Docker.app/Contents/Resources/bin"; do
    if [ -x "$dir/docker" ]; then
      export PATH="$dir:$PATH"
      break
    fi
  done
fi
command -v docker >/dev/null 2>&1 || {
  echo "Docker CLI not found. Install Docker Desktop, then rerun."
  exit 1
}

PORT=8080
STATION="${STATION:-demo_broadcast_room}"
MOUNT=radio.aac
SERVE_SUBDOMAIN="${SERVE_SUBDOMAIN:-ranjith-radio-poc}"
SERVE_SSH_KEY="${SERVE_SSH_KEY:-$HOME/.ssh/serveo_radio}"
LOG=.serveo.log

command -v ssh >/dev/null || { echo "ssh not found"; exit 1; }
command -v perl >/dev/null || { echo "perl not found"; exit 1; }

if [ ! -f "$SERVE_SSH_KEY" ]; then
  echo "Generating Serveo SSH key at $SERVE_SSH_KEY ..."
  mkdir -p "$(dirname "$SERVE_SSH_KEY")"
  ssh-keygen -t ed25519 -N "" -C "radio-poc-serveo" -f "$SERVE_SSH_KEY" >/dev/null
fi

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

strip_ansi() {
  perl -pe 's/\e\[[0-9;]*[A-Za-z]//g'
}

SSH_PID=""
CAFFEINATE_PID=""
cleanup() {
  [ -n "$SSH_PID" ] && kill "$SSH_PID" 2>/dev/null || true
  [ -n "$CAFFEINATE_PID" ] && kill "$CAFFEINATE_PID" 2>/dev/null || true
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# Keep the Mac (and its Wi-Fi) awake while the tunnel is running.
caffeinate -dimsu -w "$$" >/dev/null 2>&1 &
CAFFEINATE_PID=$!

print_urls() {
  local url="$1"
  echo
  echo "Web DJ (open on the Mac): $url/public/$STATION/dj"
  echo "AAC stream (Android):     $url/listen/$STATION/$MOUNT"
  echo "Now playing API:          $url/api/nowplaying/$STATION"
  echo
  echo "First visit in a browser shows a Serveo warning page: click 'Continue to Site'."
  echo "URL stays the same across reconnects. Keep this window open and the lid up."
  echo "Ctrl+C stops the tunnel (the container keeps running)."
}

last_url=""
delay=5
while true; do
  : >"$LOG"
  # Serveo forwards a stable public HTTPS hostname to the local AzuraCast port.
  ssh -T \
    -i "$SERVE_SSH_KEY" -o IdentitiesOnly=yes \
    -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
    -o ServerAliveInterval=30 -o ServerAliveCountMax=3 \
    -o ExitOnForwardFailure=yes -o ConnectTimeout=15 \
    -R "$SERVE_SUBDOMAIN:80:localhost:$PORT" serveo.net >"$LOG" 2>&1 &
  SSH_PID=$!

  URL=""
  for _ in $(seq 1 30); do
    kill -0 "$SSH_PID" 2>/dev/null || break
    URL=$(strip_ansi <"$LOG" | grep -m1 'Forwarding HTTP traffic from' | grep -Eo 'https://[^[:space:]]+' | head -n 1 || true)
    [ -n "$URL" ] && break
    sleep 1
  done

  if [ -n "$URL" ]; then
    if [ "$URL" != "https://$SERVE_SUBDOMAIN.serveo.net" ] && [ "$URL" != "https://$SERVE_SUBDOMAIN.serveousercontent.com" ]; then
      REG_URL=$(strip_ansi <"$LOG" | grep -Eo 'https://console\.serveo\.net/ssh/keys\?add=[^[:space:]]+' | head -n 1 || true)
      echo
      echo "NOTE: Serveo is using a temporary anonymous URL (expires after ~10 min)."
      echo "Register your SSH key to get a stable https://$SERVE_SUBDOMAIN.* URL:"
      if [ -n "$REG_URL" ]; then echo "  $REG_URL"; else echo "  https://console.serveo.net/ssh/keys"; fi
    fi
    if [ "$URL" != "$last_url" ]; then
      print_urls "$URL"
      last_url="$URL"
    else
      echo "Tunnel reconnected: $URL"
    fi
    delay=5
  else
    echo
    echo "Serveo tunnel did not come up. Last log lines:"
    strip_ansi <"$LOG" | tail -n 8
    if ! grep -q "Forwarding HTTP traffic" "$LOG" 2>/dev/null; then
      echo
      echo "If this is the first run, register this SSH key (free) at"
      echo "  https://console.serveo.net/ssh/keys"
      echo "Paste this public key:"
      cat "$SERVE_SSH_KEY.pub"
      echo "(Or pick another name: SERVE_SUBDOMAIN=my-radio ./start-poc.sh)"
    fi
  fi

  wait "$SSH_PID" 2>/dev/null || true
  SSH_PID=""
  echo "Serveo tunnel disconnected; reconnecting in ${delay}s..."
  sleep "$delay"
  delay=$(( delay * 2 ))
  [ "$delay" -gt 60 ] && delay=60
done
