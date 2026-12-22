# GAYMBOIII Native ARM64 Cartridge Starter Template

Minimal `native-arm64` C + SDL2 starter cartridge following [`docs/cartridge-spec.md`](../../docs/cartridge-spec.md).

## Build for RG35XX Pro (`linux/arm64`)

```bash
just build-builder-arm64
podman run --rm --platform linux/arm64 \
  -v "$(pwd)/templates/cartridge-native":/src -w /src \
  rg35xx-pro-arm64-builder:local \
  sh -c 'mkdir -p bin && gcc -O2 main.c $(pkg-config --cflags --libs sdl2) -o bin/game'
```

See [`docs/cartridge-spec.md`](../../docs/cartridge-spec.md) for packing and Ed25519 signing into `.gbcart.tar.gz`.
