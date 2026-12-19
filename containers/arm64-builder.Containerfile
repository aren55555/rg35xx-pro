# Reproducible linux/arm64 CGo + SDL2 build & headless simulation image.
# Debian Bookworm provides glibc 2.36 (<= muOS 2606.0's glibc 2.44) and
# libSDL2-2.0.so.0 (2.26.5 <= muOS 2606.0's 2.28.5) for clean forward ABI compatibility.
FROM mirror.gcr.io/library/golang:1.27-bookworm

RUN apt-get update && apt-get install -y --no-install-recommends \
    gcc \
    libc6-dev \
    libsdl2-dev \
    pkg-config \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /src
