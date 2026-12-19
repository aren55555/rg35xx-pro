#!/usr/bin/env bash
set -euo pipefail

# Builds the local rg35xx-pro-muos-rootfs:local OCI container image inside Colima
# (containerd) by extracting Partition 5 (rootfs ext4) and Partition 2 (bootlogo.bmp)
# directly from the verified cached MustardOS RG35XX Pro .img.gz image.

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
COLIMA_PROFILE="${COLIMA_PROFILE:-rg35xx-pro}"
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

if [ "$FORCE" -eq 0 ] && [ -f "$OUT_BOOTLOGO" ] && mise exec -- colima --profile "$COLIMA_PROFILE" nerdctl -- image inspect "$IMAGE_TAG" >/dev/null 2>&1; then
    echo "[muos-rootfs] $IMAGE_TAG and $OUT_BOOTLOGO already exist (pass --force to rebuild)."
    exit 0
fi

mkdir -p "$OUT_SIM_DIR"
echo "[muos-rootfs] Extracting real muOS 2606.0 rootfs + bootlogo.bmp inside Colima ($COLIMA_PROFILE)..."
echo "[muos-rootfs] Source image: $IMG_GZ"

mise exec -- colima ssh --profile "$COLIMA_PROFILE" -- bash -euo pipefail -s "$IMG_GZ" "$OUT_BOOTLOGO" "$IMAGE_TAG" <<'REMOTE_EOF'
IMG_GZ="$1"
OUT_BOOTLOGO="$2"
IMAGE_TAG="$3"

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
python3 - "$IMG_GZ" "$WORK_DIR" <<'PY_EOF'
import os, struct, subprocess, sys

img_gz, work_dir = sys.argv[1], sys.argv[2]
proc = subprocess.Popen(["gzip", "-dc", img_gz], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
stream = proc.stdout

def read_exact(n):
    chunks = []
    rem = n
    while rem > 0:
        b = stream.read(rem)
        if not b:
            raise RuntimeError(f"unexpected EOF with {rem} bytes remaining")
        chunks.append(b)
        rem -= len(b)
    return b"".join(chunks)

try:
    hdr_block = read_exact(1024 * 1024)
    sig, rev, hsz, crc, res, cur, bak, first, last, guid, part_lba, num_parts, part_sz = struct.unpack_from(
        "<8sIIIIQQQQ16sQII", hdr_block, 512
    )
    if sig != b"EFI PART":
        raise RuntimeError(f"unexpected GPT signature: {sig!r}")

    targets = {}
    off = part_lba * 512
    for i in range(num_parts):
        entry = hdr_block[off + i * part_sz : off + (i + 1) * part_sz]
        ptype, pguid, slba, elba, attrs = struct.unpack_from("<16s16sQQQ", entry, 0)
        if ptype == b"\x00" * 16:
            continue
        name = entry[56:128].decode("utf-16le").rstrip("\x00")
        if name in ("boot-resource", "rootfs"):
            start = slba * 512
            size = (elba - slba + 1) * 512
            targets[name] = (start, size)
            print(f"[muos-rootfs] Found partition {name!r}: offset={start} size={size // (1024 * 1024)} MiB", flush=True)

    if "boot-resource" not in targets or "rootfs" not in targets:
        raise RuntimeError(f"missing expected partitions in GPT: found {list(targets.keys())}")

    pos = len(hdr_block)
    chunk_size = 4 * 1024 * 1024

    for name in sorted(targets.keys(), key=lambda k: targets[k][0]):
        start, size = targets[name]
        while pos < start:
            data = stream.read(min(chunk_size, start - pos))
            if not data:
                raise RuntimeError(f"unexpected EOF while skipping to {start}")
            pos += len(data)

        out_path = os.path.join(work_dir, f"{name}.img")
        print(f"[muos-rootfs] Extracting {name} ({size // (1024 * 1024)} MiB)...", flush=True)
        rem = size
        with open(out_path, "wb") as out:
            while rem > 0:
                data = stream.read(min(chunk_size, rem))
                if not data:
                    raise RuntimeError(f"unexpected EOF while writing {out_path}")
                out.write(data)
                pos += len(data)
                rem -= len(data)
finally:
    proc.terminate()
    proc.wait()
PY_EOF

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
