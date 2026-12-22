#!/bin/sh
# HELP: Mount Diablo (RG35XX Pro Native Runtime)
# ICON: app
# GRID: Mount Diablo

if [ -n "${1:-}" ] && [ -d "$1" ]; then
    APP_DIR="$1"
    shift
else
    APP_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
fi

LOG_FILE="$APP_DIR/runtime.log"
if [ -n "${RG_GAME_BUNDLE:-}" ]; then
    GAME_BUNDLE="$RG_GAME_BUNDLE"
elif [ -f "$APP_DIR/game/elm.js" ]; then
    GAME_BUNDLE="$APP_DIR/game/elm.js"
else
    GAME_BUNDLE="$APP_DIR/games/mount-diablo/elm.js"
fi

# When invoked interactively from muOS (no extra CLI flags), log everything from line 1.
if [ "$#" -eq 0 ]; then
    exec >>"$LOG_FILE" 2>&1
    echo "=== RG35XX Pro runtime launch ($(basename "$APP_DIR")) $(date 2>/dev/null || true) ==="
    echo "APP_DIR=$APP_DIR"
    echo "GAME_BUNDLE=$GAME_BUNDLE"
fi

# Match muOS 2606.0's built-in application wrapper (no set -u).
if [ -r /opt/muos/script/var/stage.sh ] && [ -r /opt/muos/script/var/retro.sh ]; then
    . /opt/muos/script/var/stage.sh
    . /opt/muos/script/var/retro.sh
    SETUP_STAGE_OVERLAY
    SETUP_APP "rg-runtime" ""
fi

if [ -z "${SDL_GAMECONTROLLERCONFIG_FILE:-}" ] && [ -r /usr/lib/gamecontrollerdb.txt ]; then
    export SDL_GAMECONTROLLERCONFIG_FILE="/usr/lib/gamecontrollerdb.txt"
fi
if [ -z "${RG_NODE_BIN:-}" ] && [ -x "$APP_DIR/bin/node" ]; then
    export RG_NODE_BIN="$APP_DIR/bin/node"
fi
export HOME="$APP_DIR"

RUN_BIN="/tmp/rg-runtime"
cp "$APP_DIR/rg-runtime" "$RUN_BIN"
chmod +x "$RUN_BIN"

cd "$APP_DIR" || exit 1
if [ "$#" -gt 0 ]; then
    exec "$RUN_BIN" --mode=elm --game="$GAME_BUNDLE" "$@"
fi

# One-shot developer mode override (e.g. "audio-ab" via `just audio-ab-adb`).
# Exits non-zero when done so frontend.sh's direct-boot loop returns straight to the game.
NEXT_MODE_FILE="/tmp/rg-runtime-next-mode"
if [ -r "$NEXT_MODE_FILE" ]; then
    NEXT_MODE="$(cat "$NEXT_MODE_FILE" 2>/dev/null || true)"
    rm -f "$NEXT_MODE_FILE"
    if [ "$NEXT_MODE" = "audio-ab" ]; then
        "$RUN_BIN" --mode=audio-ab
        echo "=== rg-runtime audio-ab finished (returning to Mount Diablo) ==="
        sync
        exit 1
    fi
fi

"$RUN_BIN" --mode=launcher --data-dir="/mnt/mmc/MUOS/gaymboiii" --games-dir="$APP_DIR/games" --game="$GAME_BUNDLE"
STATUS=$?
echo "=== rg-runtime exited with status $STATUS ==="
sync
exit "$STATUS"
