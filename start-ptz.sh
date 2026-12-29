#!/bin/zsh
# Launch PTZ Local bridge (server.py) + Cloudflare Tunnel and open the hosted UI.
set -euo pipefail

export PATH="$HOME/.local/bin:/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin"

ROOT="${0:A:h}"
LOG_DIR="$HOME/Library/Logs/PTZ Local"
PORT="8765"
LOCAL_URL="http://127.0.0.1:${PORT}"
SITE_URL="${PTZ_SITE_URL:-https://ptzcontroller.pages.dev}"

SERVER_PID_FILE="$LOG_DIR/server.pid"
SERVER_LOG="$LOG_DIR/server.log"
TUNNEL_PID_FILE="$LOG_DIR/tunnel.pid"
TUNNEL_LOG="$LOG_DIR/tunnel.log"
TUNNEL_URL_FILE="$LOG_DIR/tunnel-url.txt"

mkdir -p "$LOG_DIR"

server_ready() {
  curl -fsS --max-time 1 "${LOCAL_URL}/api/state" >/dev/null 2>&1
}

pid_alive() {
  local file="$1"
  [[ -f "$file" ]] || return 1
  local pid
  pid="$(cat "$file" 2>/dev/null || true)"
  [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null
}

# 1. Start or reuse the local Python PTZ bridge (uses camera.json, preset-*.json).
if ! server_ready; then
  PYTHON_BIN="$(command -v python3 || true)"
  if [[ -z "$PYTHON_BIN" ]]; then
    echo "Python 3 is required to run PTZ Local." >&2
    osascript -e 'display alert "PTZ Local" message "Python 3 is required to run PTZ Local." as critical' >/dev/null 2>&1 || true
    exit 1
  fi
  echo "Starting PTZ Local bridge on port ${PORT}..."
  nohup "$PYTHON_BIN" "$ROOT/server.py" --host 0.0.0.0 --port "$PORT" >>"$SERVER_LOG" 2>&1 </dev/null &
  echo $! >"$SERVER_PID_FILE"

  for _ in {1..50}; do
    if server_ready; then
      break
    fi
    sleep 0.2
  done

  if ! server_ready; then
    echo "PTZ Local bridge failed to start. See $SERVER_LOG" >&2
    osascript -e 'display alert "PTZ Local" message "PTZ Local bridge failed to start. Check ~/Library/Logs/PTZ Local/server.log" as critical' >/dev/null 2>&1 || true
    exit 1
  fi
fi

echo "Local bridge ready: $LOCAL_URL"
if [[ -f "$ROOT/camera.json" ]]; then
  echo "Using config: $ROOT/camera.json"
fi

# 2. Start or reuse Cloudflare Tunnel (cloudflared) for the hosted Cloudflare Pages site.
CLOUDFLARED_BIN="$(command -v cloudflared || true)"
TUNNEL_URL=""

if [[ -n "$CLOUDFLARED_BIN" ]]; then
  if pid_alive "$TUNNEL_PID_FILE" && [[ -f "$TUNNEL_URL_FILE" ]]; then
    TUNNEL_URL="$(head -n 1 "$TUNNEL_URL_FILE" | grep -Eo 'https://[a-zA-Z0-9-]+\.trycloudflare\.com' || true)"
  fi

  if [[ -z "$TUNNEL_URL" ]]; then
    echo "Starting Cloudflare Tunnel..."
    : >"$TUNNEL_LOG"
    nohup "$CLOUDFLARED_BIN" tunnel --url "$LOCAL_URL" --no-autoupdate >>"$TUNNEL_LOG" 2>&1 </dev/null &
    echo $! >"$TUNNEL_PID_FILE"

    for _ in {1..60}; do
      TUNNEL_URL="$(grep -Eo 'https://[a-zA-Z0-9-]+\.trycloudflare\.com' "$TUNNEL_LOG" | head -n 1 || true)"
      if [[ -n "$TUNNEL_URL" ]]; then
        break
      fi
      sleep 0.5
    done
  fi
fi

# 3. Open the hosted Cloudflare site connected to this Mac's tunnel (or fall back to local).
if [[ -n "$TUNNEL_URL" ]]; then
  OPEN_URL="${SITE_URL}/?bridge=${TUNNEL_URL}"
  {
    echo "$TUNNEL_URL"
    echo "$OPEN_URL"
  } >"$TUNNEL_URL_FILE"
  echo "Cloudflare Tunnel ready: $TUNNEL_URL"
  echo "Open website: $OPEN_URL"
else
  OPEN_URL="$LOCAL_URL"
  echo "Cloudflare Tunnel unavailable; opening local controller: $OPEN_URL"
fi

if [[ "${PTZ_NO_OPEN:-0}" != "1" ]]; then
  /usr/bin/open "$OPEN_URL"
fi
