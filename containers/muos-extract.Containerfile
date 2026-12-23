# Tiny native (host-arch) helper used by scripts/build-muos-rootfs.sh on Linux
# to read the carved muOS partitions without loop mounts or sudo (rootless Podman):
#   mtools   -> copy bootlogo.bmp out of the FAT boot-resource partition (p2)
#   fuse2fs  -> mount the ext4 rootfs partition (p5) read-only via FUSE so tar sees exact
#               owners, modes (setuid), symlinks, hardlinks and device nodes
FROM mirror.gcr.io/library/debian:bookworm-slim

RUN apt-get update \
    && apt-get install -y --no-install-recommends fuse2fs mtools \
    && rm -rf /var/lib/apt/lists/*
