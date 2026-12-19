#!/usr/bin/env bash
set -euo pipefail

# Builds the minimal SDL 2.28.5 (dummy video/audio, libc+libm only),
# librgsim_sdl2.so (LD_PRELOAD interposer), and the unmodified C sdl2-demo
# binary inside Colima, exporting them to .build/sim-shim/.

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
COLIMA_PROFILE="${COLIMA_PROFILE:-rg35xx-pro}"
DOCKER_CTX="colima-${COLIMA_PROFILE}"
IMAGE_TAG="rg35xx-pro-sdl2-shim:local"
OUT_DIR="$ROOT_DIR/.build/sim-shim"
FORCE=0

if [ "${1:-}" = "--force" ]; then
    FORCE=1
fi

if [ "$FORCE" -eq 0 ] && [ -f "$OUT_DIR/libSDL2-2.0.so.0" ] && [ -f "$OUT_DIR/librgsim_sdl2.so" ] && [ -f "$OUT_DIR/sdl2-demo" ]; then
    echo "[sdl2-shim] .build/sim-shim already built (pass --force to rebuild)."
    exit 0
fi

mkdir -p "$OUT_DIR"
mise exec -- docker --context "$DOCKER_CTX" image inspect rg35xx-pro-arm64-builder:local >/dev/null 2>&1 || (cd "$ROOT_DIR" && just build-builder-arm64)
echo "[sdl2-shim] Building minimal SDL 2.28.5 + librgsim_sdl2.so inside Colima ($COLIMA_PROFILE)..."
mise exec -- docker --context "$DOCKER_CTX" build \
    --pull=false \
    --platform linux/arm64 \
    -f "$ROOT_DIR/docker/sdl2-shim.Dockerfile" \
    -t "$IMAGE_TAG" \
    "$ROOT_DIR"

echo "[sdl2-shim] Extracting artifacts to $OUT_DIR..."
mise exec -- docker --context "$DOCKER_CTX" run --rm \
    --platform linux/arm64 \
    -v "$OUT_DIR":/export \
    "$IMAGE_TAG" \
    sh -eu -c 'cp -a /out/libSDL2-2.0.so.0 /out/libSDL2.so /out/librgsim_sdl2.so /out/sdl2-demo /export/'

ls -lh "$OUT_DIR"
