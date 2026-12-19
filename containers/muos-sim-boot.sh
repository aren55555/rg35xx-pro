#!/bin/sh
# Simulated muOS 2606.0 Andromeda boot entrypoint running inside the real extracted
# RG35XX Pro muOS rootfs container (rg35xx-pro-muos-rootfs:local).
set -eu

APP_NAME="${RG_APP_NAME:-Hello Pixels}"
MMC_DIR="/mnt/mmc"
APP_DIR="$MMC_DIR/MUOS/application/$APP_NAME"
INIT_DIR="$MMC_DIR/MUOS/init"
LOG_DIR="$MMC_DIR/MUOS/log"

echo "============================================================"
echo "[muos-sim] RG35XX Pro Virtual muOS 2606.0 Andromeda Boot"
echo "[muos-sim] Arch: $(uname -m) | Kernel: $(uname -r) | Shell: $(readlink /bin/sh 2>/dev/null || echo /bin/sh)"
if [ -r /etc/os-release ]; then
    echo "[muos-sim] Rootfs: $(grep -E '^PRETTY_NAME=' /etc/os-release | cut -d= -f2- | tr -d '"')"
fi
echo "[muos-sim] Virtual SD (/mnt/mmc) | Virtual Sysfs (/run/sim-sysfs)"
echo "============================================================"

# Mirror muOS's real /run/muos/storage/* directory layout from /mnt/mmc/MUOS.
mkdir -p /run/muos/storage "$MMC_DIR/MUOS/application" "$INIT_DIR" "$LOG_DIR" "$MMC_DIR/MUOS/save"
for sub in application init save bios music theme; do
    mkdir -p "$MMC_DIR/MUOS/$sub"
    if [ ! -e "/run/muos/storage/$sub" ]; then
        ln -s "$MMC_DIR/MUOS/$sub" "/run/muos/storage/$sub"
    fi
done

# Mirror /opt/muos/script/mux/sdl_map.sh by ensuring /usr/lib/gamecontrollerdb.txt is available.
if [ ! -r /usr/lib/gamecontrollerdb.txt ] && [ -r /opt/muos/device/config/board/sdl_map ]; then
    ln -sf /opt/muos/device/config/board/sdl_map /usr/lib/gamecontrollerdb.txt
fi
if [ -r /usr/lib/gamecontrollerdb.txt ]; then
    export SDL_GAMECONTROLLERCONFIG_FILE="/usr/lib/gamecontrollerdb.txt"
fi

# Report virtual hardware sysfs state if mounted by rgsim.
if [ -r /run/sim-sysfs/axp2202-battery/capacity ]; then
    echo "[muos-sim] PMIC axp2202: battery=$(cat /run/sim-sysfs/axp2202-battery/capacity)% usb_online=$(cat /run/sim-sysfs/axp2202-usb/online 2>/dev/null || echo 0) hdmi=$(cat /run/sim-sysfs/hdmi/state 2>/dev/null || echo 0)"
fi

# Execute user_init hooks from /mnt/mmc/MUOS/init/*.sh (mirrors /opt/muos/script/system/user_init.sh).
USER_INIT_LOG="$LOG_DIR/user_init.log"
: > "$USER_INIT_LOG"
FOUND_INIT=0
for script in "$INIT_DIR"/*.sh; do
    [ -e "$script" ] || continue
    FOUND_INIT=1
    echo "[muos-sim] user_init: running $script"
    if sh "$script" >>"$USER_INIT_LOG" 2>&1; then
        echo "[muos-sim] user_init: $script exited 0"
    else
        echo "[muos-sim] user_init: $script failed ($?)" >&2
    fi
done
if [ "$FOUND_INIT" -eq 0 ]; then
    echo "[muos-sim] user_init: no hooks in /mnt/mmc/MUOS/init/*.sh"
fi

# If RG_CUSTOM_CMD is provided, launch any unmodified Linux ARM64 SDL2 binary directly.
if [ -n "${RG_CUSTOM_CMD:-}" ]; then
    echo "[muos-sim] Launching custom command via libSDL2 shim: $RG_CUSTOM_CMD"
    exec /bin/sh -c "$RG_CUSTOM_CMD"
fi

# Verify target app and real muOS dynamic library linkage (glibc + libSDL2-2.0.so.0).
if [ ! -x "$APP_DIR/mux_launch.sh" ]; then
    echo "[muos-sim] ERROR: $APP_DIR/mux_launch.sh not found on virtual SD card" >&2
    exit 1
fi

if [ -x "$APP_DIR/rg-runtime" ] && command -v ldd >/dev/null 2>&1; then
    echo "[muos-sim] Verifying dynamic linkage against real muOS 2606.0 rootfs:"
    ldd "$APP_DIR/rg-runtime" | sed 's/^/[muos-sim]   /'
fi

echo "[muos-sim] Launching $APP_DIR/mux_launch.sh (RG_SDL_SIM_ADDR=${RG_SDL_SIM_ADDR:-<unset>} RG_SIM_ADDR=${RG_SIM_ADDR:-<unset>})"
exec sh "$APP_DIR/mux_launch.sh" "$APP_DIR" "$@"
