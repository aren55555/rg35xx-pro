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

if [ -z "${SDL_GAMECONTROLLERCONFIG_FILE:-}" ] && [ -r /usr/lib/gamecontrollerdb.txt ]; then
    export SDL_GAMECONTROLLERCONFIG_FILE="/usr/lib/gamecontrollerdb.txt"
fi
export HOME="$APP_DIR"

RUN_BIN="/tmp/rg-runtime"
cp "$APP_DIR/rg-runtime" "$RUN_BIN"
chmod +x "$RUN_BIN"

cd "$APP_DIR" || exit 1
if [ "$#" -gt 0 ]; then
    exec "$RUN_BIN" --mode=elm --game="$GAME_BUNDLE" "$@"
fi

"$RUN_BIN" --mode=elm --game="$GAME_BUNDLE"
STATUS=$?
echo "=== rg-runtime exited with status $STATUS ==="
exit "$STATUS"
