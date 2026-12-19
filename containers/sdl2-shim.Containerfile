# Builds a zero-desktop-dependency libSDL2-2.0.so.0 (SDL 2.28.5, matching muOS 2606.0)
# with dummy video/audio + software renderer enabled, alongside librgsim_sdl2.so
# (our LD_PRELOAD interposer) so ANY unmodified Linux ARM64 SDL2 app runs inside rgsim.
FROM mirror.gcr.io/library/golang:1.27-bookworm

RUN apt-get update && apt-get install -y --no-install-recommends \
    gcc \
    libc6-dev \
    libsdl2-dev \
    pkg-config \
    && rm -rf /var/lib/apt/lists/*

ARG SDL2_VERSION=2.28.5

WORKDIR /build

RUN curl -fsSL "https://github.com/libsdl-org/SDL/releases/download/release-${SDL2_VERSION}/SDL2-${SDL2_VERSION}.tar.gz" -o sdl2.tar.gz \
    && tar -xzf sdl2.tar.gz \
    && cd "SDL2-${SDL2_VERSION}" \
    && ./configure \
        --prefix=/opt/sdl2-sim \
        --disable-static \
        --enable-shared \
        --enable-video-dummy \
        --enable-audio-dummy \
        --enable-render \
        --enable-joystick \
        --enable-joystick-virtual \
        --disable-video-x11 \
        --disable-video-wayland \
        --disable-video-kmsdrm \
        --disable-video-opengl \
        --disable-video-opengles \
        --disable-video-vulkan \
        --disable-pulseaudio \
        --disable-alsa \
        --disable-oss \
        --disable-sndio \
        --disable-pipewire \
        --disable-dbus \
        --disable-ibus \
        --disable-fcitx \
        --disable-libudev \
        --disable-haptic \
        --disable-sensor \
    && make -j"$(nproc)" \
    && make install \
    && rm -rf /build/sdl2.tar.gz "/build/SDL2-${SDL2_VERSION}"

COPY shim/sdl2/rgsim_sdl2.c /build/rgsim_sdl2.c
COPY examples/sdl2-demo/main.c /build/sdl2_demo.c

RUN mkdir -p /out \
    && cp -L /opt/sdl2-sim/lib/libSDL2-2.0.so.0 /out/libSDL2-2.0.so.0 \
    && ln -sf libSDL2-2.0.so.0 /out/libSDL2.so \
    && gcc -O2 -Wall -Wextra -Werror -shared -fPIC \
        -I/opt/sdl2-sim/include/SDL2 \
        /build/rgsim_sdl2.c \
        -o /out/librgsim_sdl2.so \
        -ldl -lpthread \
    && gcc -O2 -Wall -Wextra -Werror \
        -I/opt/sdl2-sim/include/SDL2 \
        /build/sdl2_demo.c \
        -o /out/sdl2-demo \
        -L/opt/sdl2-sim/lib -lSDL2 -lm \
    && ldd /out/libSDL2-2.0.so.0 \
    && ldd /out/librgsim_sdl2.so \
    && ldd /out/sdl2-demo
