# Fast native x86_64 -> linux/arm64 CGo + SDL2 cross-compiler image (zero QEMU emulation).
# Uses the exact same Debian Bookworm glibc 2.36 + libSDL2 2.26.5 ABI as arm64-builder.Containerfile.
FROM mirror.gcr.io/library/golang:1.27-bookworm

RUN dpkg --add-architecture arm64 \
    && apt-get update \
    && apt-get install -y --no-install-recommends \
        gcc-aarch64-linux-gnu \
        libc6-dev-arm64-cross \
        libsdl2-dev:arm64 \
        pkg-config \
    && rm -rf /var/lib/apt/lists/*

ENV GOOS=linux \
    GOARCH=arm64 \
    CGO_ENABLED=1 \
    CC=aarch64-linux-gnu-gcc \
    PKG_CONFIG_PATH=/usr/lib/aarch64-linux-gnu/pkgconfig \
    PKG_CONFIG_ALLOW_CROSS=1

WORKDIR /src
