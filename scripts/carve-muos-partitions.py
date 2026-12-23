#!/usr/bin/env python3
"""Stream a MustardOS RG35XX Pro .img.gz once and carve out the GPT partitions
named boot-resource (p2, FAT bootlogo) and rootfs (p5, ext4) as raw images.

usage: carve-muos-partitions.py <image.img.gz> <out-dir>
writes <out-dir>/boot-resource.img and <out-dir>/rootfs.img
"""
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
