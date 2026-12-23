#!/usr/bin/env bash
set -euo pipefail

# Builds the local rg35xx-pro-muos-rootfs:local OCI container image by extracting
# Partition 5 (rootfs ext4) and Partition 2 (bootlogo.bmp) directly from the verified
# cached MustardOS RG35XX Pro .img.gz image.
#
#   macOS: inside the Colima VM (containerd), via sudo loop mounts + nerdctl import.
#   Linux: rootless Podman, no sudo: fuse2fs/mtools in a small helper container + podman import.
# Override with RG_SIM_CONTAINER=podman|colima.

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
COLIMA_PROFILE="${COLIMA_PROFILE:-rg35xx-pro}"
EXTRACT_IMAGE="rg35xx-pro-muos-extract:local"
CARVER="$ROOT_DIR/scripts/carve-muos-partitions.py"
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
IMAGE_TAG="${MUOS_ROOTFS_IMAGE:-rg35xx-pro-muos-rootfs:local}"
FORCE=0

if [ "${1:-}" = "--force" ]; then
    FORCE=1
    shift
fi

DEFAULT_IMG_FILENAME="$(grep -E '^[[:space:]]*image_filename[[:space:]]*=' "$ROOT_DIR/config/device.toml" 2>/dev/null | head -n1 | cut -d'"' -f2 || true)"
DEFAULT_IMG_FILENAME="${DEFAULT_IMG_FILENAME:-MustardOS_RG35XX-PRO_2606.0_ANDROMEDA-db2a3bd0.img.gz}"
IMG_GZ="${1:-$ROOT_DIR/.build/cache/$DEFAULT_IMG_FILENAME}"
OUT_SIM_DIR="$ROOT_DIR/.build/sim"
OUT_BOOTLOGO="$OUT_SIM_DIR/bootlogo.bmp"

if [ ! -f "$IMG_GZ" ]; then
    echo "error: cached muOS image not found at $IMG_GZ" >&2
    echo "hint: run 'just flash' (dry-run) or download the pinned image from config/device.toml first." >&2
    exit 1
fi

if [ "$FORCE" -eq 0 ] && [ -f "$OUT_BOOTLOGO" ] && container image inspect "$IMAGE_TAG" >/dev/null 2>&1; then
    echo "[muos-rootfs] $IMAGE_TAG and $OUT_BOOTLOGO already exist (pass --force to rebuild)."
    exit 0
fi

mkdir -p "$OUT_SIM_DIR"

if [ "$RG_SIM_CONTAINER" = "podman" ]; then
    echo "[muos-rootfs] Extracting real muOS 2606.0 rootfs + bootlogo.bmp with rootless Podman..."
    echo "[muos-rootfs] Source image: $IMG_GZ"

    WORK_DIR="$ROOT_DIR/.build/.muos-extract-$$"
    cleanup() {
        rm -rf "$WORK_DIR"
    }
    trap cleanup EXIT
    mkdir -p "$WORK_DIR"

    echo "[muos-rootfs] Streaming .img.gz once to carve boot-resource (p2) and rootfs (p5)..."
    python3 "$CARVER" "$IMG_GZ" "$WORK_DIR"

    echo "[muos-rootfs] Building helper image $EXTRACT_IMAGE (fuse2fs + mtools)..."
    podman build -q -f "$ROOT_DIR/containers/muos-extract.Containerfile" -t "$EXTRACT_IMAGE" "$ROOT_DIR/containers" >/dev/null

    echo "[muos-rootfs] Copying bootlogo.bmp out of boot-resource (p2)..."
    if podman run --rm -v "$WORK_DIR":/work:ro -v "$OUT_SIM_DIR":/out "$EXTRACT_IMAGE" \
        mcopy -n -i /work/boot-resource.img ::bootlogo.bmp /out/bootlogo.bmp; then
        echo "[muos-rootfs] Extracted bootlogo.bmp ($(wc -c < "$OUT_BOOTLOGO") bytes)"
    else
        echo "[muos-rootfs] Warning: bootlogo.bmp not found in boot-resource" >&2
    fi
    rm -f "$WORK_DIR/boot-resource.img"

    # fuse2fs mounts the ext4 image read-only inside the rootless container (FUSE is
    # allowed in user namespaces), so tar records the rootfs's exact numeric owners,
    # setuid/setgid modes, symlinks, hardlinks and device nodes without sudo or loop devices.
    echo "[muos-rootfs] Mounting rootfs (p5) via fuse2fs and importing into Podman as $IMAGE_TAG..."
    podman run --rm --device /dev/fuse --cap-add SYS_ADMIN -v "$WORK_DIR":/work:ro "$EXTRACT_IMAGE" sh -euc '
        mkdir /rootfs
        fuse2fs -o ro,allow_other /work/rootfs.img /rootfs >&2
        tar --numeric-owner -C /rootfs -cf - .
    ' | podman import \
        --os linux --arch arm64 \
        --message "Extracted from RG35XX Pro MustardOS 2606.0 Andromeda rootfs" \
        - "$IMAGE_TAG"

    echo "[muos-rootfs] Verifying imported image..."
    podman run --rm --platform linux/arm64 "$IMAGE_TAG" /bin/sh -c '
        echo "OS: $(grep PRETTY_NAME /etc/os-release 2>/dev/null || echo unknown)"
        ls -lh /usr/lib/libSDL2-2.0.so.0 /lib/libc.so.6 /opt/muos/script/mux/frontend.sh
    '
    echo "[muos-rootfs] Done! Image ready: $IMAGE_TAG"
    exit 0
fi

echo "[muos-rootfs] Extracting real muOS 2606.0 rootfs + bootlogo.bmp inside Colima ($COLIMA_PROFILE)..."
echo "[muos-rootfs] Source image: $IMG_GZ"

mise exec -- colima ssh --profile "$COLIMA_PROFILE" -- bash -euo pipefail -s "$IMG_GZ" "$OUT_BOOTLOGO" "$IMAGE_TAG" "$CARVER" <<'REMOTE_EOF'
IMG_GZ="$1"
OUT_BOOTLOGO="$2"
IMAGE_TAG="$3"
CARVER="$4"

WORK_DIR="/tmp/muos-extract-$$"
MNT_P2="$WORK_DIR/mnt-p2"
MNT_P5="$WORK_DIR/mnt-p5"

cleanup() {
    sudo umount "$MNT_P5" 2>/dev/null || true
    sudo umount "$MNT_P2" 2>/dev/null || true
    sudo rm -rf "$WORK_DIR"
}
trap cleanup EXIT

mkdir -p "$MNT_P2" "$MNT_P5"

echo "[muos-rootfs] Streaming .img.gz once to carve boot-resource (p2) and rootfs (p5)..."
python3 "$CARVER" "$IMG_GZ" "$WORK_DIR"

echo "[muos-rootfs] Mounting boot-resource (p2) to extract bootlogo.bmp..."
sudo mount -o loop,ro "$WORK_DIR/boot-resource.img" "$MNT_P2"
if [ -f "$MNT_P2/bootlogo.bmp" ]; then
    cp "$MNT_P2/bootlogo.bmp" "$OUT_BOOTLOGO"
    echo "[muos-rootfs] Extracted bootlogo.bmp ($(wc -c < "$OUT_BOOTLOGO") bytes)"
else
    echo "[muos-rootfs] Warning: bootlogo.bmp not found in boot-resource" >&2
fi
sudo umount "$MNT_P2"
rm -f "$WORK_DIR/boot-resource.img"

echo "[muos-rootfs] Mounting rootfs (p5) and importing into containerd as $IMAGE_TAG..."
sudo mount -o loop,ro "$WORK_DIR/rootfs.img" "$MNT_P5"
sudo tar --numeric-owner -C "$MNT_P5" -cf - . | sudo nerdctl import \
    --platform linux/arm64 \
    --message "Extracted from RG35XX Pro MustardOS 2606.0 Andromeda rootfs" \
    - "$IMAGE_TAG"

echo "[muos-rootfs] Verifying imported image..."
sudo nerdctl run --rm --platform linux/arm64 "$IMAGE_TAG" /bin/sh -c '
    echo "OS: $(grep PRETTY_NAME /etc/os-release 2>/dev/null || echo unknown)"
    ls -lh /usr/lib/libSDL2-2.0.so.0 /lib/libc.so.6 /opt/muos/script/mux/frontend.sh
'
REMOTE_EOF

echo "[muos-rootfs] Done! Image ready: $IMAGE_TAG"
