#!/usr/bin/env bash
# One-command cloud preview for this fork in a Freebuff cloud VM (no root, no display).
#   bash scripts/cloud-preview.sh                 install/build/start what is missing
#   bash scripts/cloud-preview.sh --restart       restart Electron
#   bash scripts/cloud-preview.sh --rebuild-main  rebuild the dev main bundle, then restart
#   bash scripts/cloud-preview.sh --stop          stop the stack
# Runs Xvfb :1 -> x11vnc :5900 -> noVNC on :3000, Vite on :5173, Electron on the Vite URL.
# Open the Freebuff preview panel (port 3000). Renderer edits hot-reload; main edits need --rebuild-main.
# State lives in <repo>/../gui-prefix (override the parent with DYAD_CLOUD_WORKDIR).
set -uo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORKDIR="${DYAD_CLOUD_WORKDIR:-$(cd "$REPO_DIR/.." && pwd)}"
GP="$WORKDIR/gui-prefix"
PREFIX="$GP/root"
RUN_DIR="$GP/run"
LOG_DIR="$GP/logs"
FORGE_LOG="$LOG_DIR/forge-build.log"

MODE=start
for arg in "$@"; do
  case "$arg" in
    --restart) MODE=restart ;;
    --rebuild-main) MODE=rebuild ;;
    --stop) MODE=stop ;;
    -h|--help) sed -n '2,9p' "$0"; exit 0 ;;
    *) echo "unknown option: $arg (try --help)" >&2; exit 2 ;;
  esac
done

say() { printf '[cloud-preview] %s\n' "$*"; }
die() { printf '[cloud-preview] ERROR: %s\n' "$*" >&2; exit 1; }
port_in_use() { ss -ltn 2>/dev/null | grep -q ":$1 "; }

stop_stack() {
  pkill -x electron 2>/dev/null || true
  for name in vite websockify x11vnc xvfb; do
    local f="$RUN_DIR/$name.pid"
    if [ -f "$f" ]; then
      kill "$(cat "$f")" 2>/dev/null || true
      rm -f "$f"
    fi
  done
  sleep 1
}

stop_app() {
  pkill -x electron 2>/dev/null || true
  if [ -f "$RUN_DIR/vite.pid" ]; then
    kill "$(cat "$RUN_DIR/vite.pid")" 2>/dev/null || true
    rm -f "$RUN_DIR/vite.pid"
  fi
  sleep 1
}

cd "$REPO_DIR" || die "repo not found: $REPO_DIR"
mkdir -p "$RUN_DIR" "$LOG_DIR"

if [ "$MODE" = stop ]; then
  stop_stack
  say "stopped."
  exit 0
fi

# --- 1. Node dependencies and the Electron binary ---------------------------
if [ ! -x node_modules/.bin/vite ] || [ ! -x node_modules/.bin/electron ]; then
  say "installing Node dependencies (npm ci, a few minutes)..."
  npm ci > "$LOG_DIR/npm-ci.log" 2>&1 || die "npm ci failed; see $LOG_DIR/npm-ci.log"
fi
if [ ! -x node_modules/electron/dist/electron ]; then
  say "downloading the Electron binary..."
  npm run hydrate-electron > "$LOG_DIR/hydrate-electron.log" 2>&1 || die "hydrate-electron failed; see $LOG_DIR/hydrate-electron.log"
fi

# --- 2. GUI stack without root (Xvfb, x11vnc, noVNC, GTK libs) --------------
if [ ! -x "$PREFIX/usr/bin/Xvfb" ] || [ ! -f "$GP/env.sh" ] || [ ! -f "$GP/patch/Xvfb" ] \
  || [ ! -f "$GP/fonts.conf" ] || [ ! -f "$GP/loaders.cache" ]; then
  say "setting up the user-local GUI stack in $GP (first time, about 2 minutes)..."
  bash "$REPO_DIR/scripts/cloud-preview/setup-gui-prefix.sh" "$WORKDIR" || die "GUI prefix setup failed"
fi
# shellcheck disable=SC1091
source "$GP/env.sh"

# --- 3. Dev main bundle (Electron main, preload, workers) -------------------
needs_build=0
[ "$MODE" = rebuild ] && needs_build=1
[ -f .vite/build/main_bootstrap.js ] || needs_build=1
if [ "$needs_build" = 0 ] && [ -n "$(find src/main.ts src/main_bootstrap.ts src/preload.ts package.json vite.main.config.mts vite.preload.config.mts -newer .vite/build/main_bootstrap.js 2>/dev/null | head -1)" ]; then
  needs_build=1
fi

if [ "$needs_build" = 1 ]; then
  say "building the dev bundle (one target at a time, 1.75 GB heap). Takes 1-2 minutes..."
  stop_app
  BACKUP="$WORKDIR/.forge.config.ts.cloud-backup"
  cp -p forge.config.ts "$BACKUP"
  restore_forge() { cp -p "$BACKUP" forge.config.ts 2>/dev/null || true; rm -f "$BACKUP"; }

  python3 - <<'PY' || { restore_forge; die "could not patch forge.config.ts"; }
import pathlib

p = pathlib.Path("forge.config.ts")
s = p.read_text()
needle = "    new VitePlugin({\n"
if "concurrent: false" not in s:
    if needle not in s:
        raise SystemExit("VitePlugin block not found in forge.config.ts")
    p.write_text(s.replace(needle, needle + "      concurrent: false,\n", 1))
PY

  rm -f .vite/build/main_bootstrap.js "$FORGE_LOG"
  ( source "$GP/env.sh"
    NODE_ENV=development NODE_OPTIONS="--max-old-space-size=1792 --max-semi-space-size=16" \
      setsid node node_modules/@electron-forge/cli/dist/electron-forge.js start > "$FORGE_LOG" 2>&1 &
    echo $! > "$RUN_DIR/forge.pid" )
  forge_pid="$(cat "$RUN_DIR/forge.pid")"

  built=0
  for _ in $(seq 1 100); do
    n="$(grep -c "target built" "$FORGE_LOG" 2>/dev/null || true)"
    if [ "${n:-0}" -ge 5 ]; then built=1; break; fi
    kill -0 "$forge_pid" 2>/dev/null || break
    sleep 3
  done
  kill -TERM -- "-$forge_pid" 2>/dev/null || kill -TERM "$forge_pid" 2>/dev/null || true
  sleep 1
  kill -KILL -- "-$forge_pid" 2>/dev/null || true
  pkill -x electron 2>/dev/null || true
  rm -f "$RUN_DIR/forge.pid"
  restore_forge

  if [ "$built" != 1 ] || [ ! -f .vite/build/main_bootstrap.js ]; then
    say "last lines of $FORGE_LOG:"
    tail -15 "$FORGE_LOG" 2>/dev/null || true
    die "dev bundle build failed; see $FORGE_LOG"
  fi
  for _ in 1 2 3 4 5; do port_in_use 5173 || break; sleep 1; done
  if port_in_use 5173; then
    leftover="$(ss -ltnp 2>/dev/null | grep ':5173 ' | grep -o 'pid=[0-9]*' | head -1 | cut -d= -f2)"
    [ -n "${leftover:-}" ] && kill "$leftover" 2>/dev/null
    sleep 1
  fi
  say "dev bundle built."
fi

# --- 4. Virtual display, VNC and noVNC on port 3000 -------------------------
mkdir -p /tmp/xkb
ln -sf "$PREFIX/usr/bin/xkbcomp" /tmp/xkb/xkbcomp
if ! pgrep -x Xvfb >/dev/null; then
  rm -f /tmp/.X1-lock /tmp/.X11-unix/X1
  nohup "$GP/patch/Xvfb" :1 -screen 0 1440x900x24 -nolisten tcp \
    -xkbdir "$PREFIX/usr/share/X11/xkb" > "$LOG_DIR/xvfb.log" 2>&1 &
  echo $! > "$RUN_DIR/xvfb.pid"
  sleep 2
fi
pgrep -x Xvfb >/dev/null || die "Xvfb did not start; see $LOG_DIR/xvfb.log"

if ! pgrep -x x11vnc >/dev/null; then
  nohup x11vnc -display :1 -forever -shared -nopw -localhost -rfbport 5900 \
    > "$LOG_DIR/x11vnc.log" 2>&1 &
  echo $! > "$RUN_DIR/x11vnc.pid"
  sleep 1
fi

if ! port_in_use 3000; then
  mkdir -p "$PREFIX/usr/share/novnc"
  printf '%s\n' '<!doctype html><meta charset="utf-8"><title>Cipher (cloud preview)</title><meta http-equiv="refresh" content="0; url=vnc.html?autoconnect=true&resize=scale&reconnect=true&reconnect_delay=2000">' \
    > "$PREFIX/usr/share/novnc/index.html"
  nohup websockify --web "$PREFIX/usr/share/novnc" 3000 127.0.0.1:5900 \
    > "$LOG_DIR/websockify.log" 2>&1 &
  echo $! > "$RUN_DIR/websockify.pid"
  sleep 2
fi

# --- 5. Renderer dev server and Electron ------------------------------------
if [ "$MODE" = restart ]; then
  pkill -x electron 2>/dev/null || true
  sleep 1
fi

vite_pid=""
if ! port_in_use 5173; then
  NODE_ENV=development nohup ./node_modules/.bin/vite \
    --config vite.renderer.config.mts --port 5173 --strictPort \
    > "$WORKDIR/renderer-dev.log" 2>&1 &
  vite_pid=$!
  echo "$vite_pid" > "$RUN_DIR/vite.pid"
fi
# Vite needs a moment to bind, and its first request can be slow while it transforms.
vite_up=0
for _ in $(seq 1 45); do
  if curl -fsS -o /dev/null --max-time 5 http://localhost:5173/ 2>/dev/null; then
    vite_up=1
    break
  fi
  if [ -n "$vite_pid" ] && ! kill -0 "$vite_pid" 2>/dev/null; then
    break
  fi
  sleep 2
done
if [ "$vite_up" != 1 ]; then
  if port_in_use 5173; then
    vite_up=1
  else
    tail -10 "$WORKDIR/renderer-dev.log" 2>/dev/null || true
    die "renderer dev server did not start; see $WORKDIR/renderer-dev.log"
  fi
fi

if ! pgrep -x electron >/dev/null; then
  rm -f userData/session.lock
  NODE_ENV=development nohup ./node_modules/.bin/electron . > "$WORKDIR/electron-run.log" 2>&1 &
  echo $! > "$RUN_DIR/electron.pid"
fi
electron_up=0
for _ in $(seq 1 20); do
  if pgrep -x electron >/dev/null; then
    sleep 2
    if pgrep -x electron >/dev/null; then electron_up=1; break; fi
  fi
  sleep 1
done
[ "$electron_up" = 1 ] || die "Electron did not stay running; see $WORKDIR/electron-run.log"

# --- 6. Status ---------------------------------------------------------------
viewer=down
curl -fsS -o /dev/null --max-time 5 http://127.0.0.1:3000/ 2>/dev/null && viewer=up
say "ready."
say "  preview viewer : port 3000 ($viewer) - open the Freebuff preview panel; reload the tab if it says 'Failed to connect'"
say "  renderer       : http://localhost:5173/ (internal; loaded by Electron)"
say "  logs           : $LOG_DIR, $WORKDIR/renderer-dev.log, $WORKDIR/electron-run.log"
say "  restart / stop : bash scripts/cloud-preview.sh --restart | --stop"
