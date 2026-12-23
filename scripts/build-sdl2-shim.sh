#!/usr/bin/env bash
set -euo pipefail

# Builds the minimal SDL 2.28.5 (dummy video/audio, libc+libm only),
# librgsim_sdl2.so (LD_PRELOAD interposer), and the unmodified C sdl2-demo
# binary inside a linux/arm64 container, exporting them to .build/sim-shim/.
# Uses native rootless Podman on Linux and Colima (containerd + nerdctl) on macOS,
# matching the justfile. Override with RG_SIM_CONTAINER=podman|colima.

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
COLIMA_PROFILE="${COLIMA_PROFILE:-rg35xx-pro}"
if [ -z "${RG_SIM_CONTAINER:-}" ]; then
    if [ "$(uname -s)" = "Linux" ]; then RG_SIM_CONTAINER=podman; else RG_SIM_CONTAINER=colima; fi
fi
container() {
    if [ "$RG_SIM_CONTAINER" = "podman" ]; then
        podman "$@"
    else
        mise exec -- colima --profile "$COLIMA_PROFILE" nerdctl -- "$@"
    fi
}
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

# Stage only the two C sources into a tiny build context inside $ROOT_DIR/.build
# (which is mounted in Colima) so the builder never scans .git or large .img.gz caches.
STAGE_DIR="$ROOT_DIR/.build/.sdl2-shim-ctx-$$"
cleanup() {
    rm -rf "$STAGE_DIR"
}
trap cleanup EXIT

mkdir -p "$STAGE_DIR/shim/sdl2" "$STAGE_DIR/examples/sdl2-demo"
cp "$ROOT_DIR/shim/sdl2/rgsim_sdl2.c" "$STAGE_DIR/shim/sdl2/rgsim_sdl2.c"
cp "$ROOT_DIR/examples/sdl2-demo/main.c" "$STAGE_DIR/examples/sdl2-demo/main.c"

echo "[sdl2-shim] Building minimal SDL 2.28.5 + librgsim_sdl2.so inside linux/arm64 container ($RG_SIM_CONTAINER)..."
container build \
    --platform linux/arm64 \
    -f "$ROOT_DIR/containers/sdl2-shim.Containerfile" \
    -t "$IMAGE_TAG" \
    "$STAGE_DIR"

echo "[sdl2-shim] Extracting artifacts to $OUT_DIR..."
container run --rm \
    --platform linux/arm64 \
    -v "$OUT_DIR":/export \
    "$IMAGE_TAG" \
    sh -eu -c 'cp -a /out/libSDL2-2.0.so.0 /out/libSDL2.so /out/librgsim_sdl2.so /out/sdl2-demo /export/'

ls -lh "$OUT_DIR"
