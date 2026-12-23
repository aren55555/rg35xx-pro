# rg35xx-pro - every command runs inside the mise toolchain (see mise.toml).

set shell := ["bash", "-euo", "pipefail", "-c"]

mise := "mise exec --"
adb := mise + " adb"
colima_profile := "rg35xx-pro"
container_cli := if os() == "linux" { "podman" } else { mise + " colima --profile " + colima_profile + " nerdctl --" }
has_sdl2 := if path_exists("/opt/homebrew/include/SDL2/SDL.h") == "true" { "true" } else if path_exists("/usr/include/SDL2/SDL.h") == "true" { "true" } else { "false" }
go_sdl_tags := if has_sdl2 == "true" { "" } else { "-tags nosdl2" }
lint_sdl_tags := if has_sdl2 == "true" { "" } else { "--build-tags=nosdl2" }

# List available recipes
default:
    @just --list

# Install all toolchain dependencies pinned in mise.toml
setup:
    mise install

# Verify pinned toolchain binaries are installed and active
doctor: setup
    {{mise}} go version
    {{mise}} golangci-lint --version
    {{mise}} buf --version
    {{mise}} just --version
    if [ "$(uname -s)" = "Linux" ]; then podman --version; else {{mise}} colima version && {{mise}} limactl --version; fi
    {{adb}} --version

# Lint and regenerate Go + Connect RPC protobuf bindings from proto/gaymboiii/v1/*.proto (100% offline via GOMODCACHE)
proto:
    mkdir -p .build/bin
    GOPROXY=off {{mise}} go build -o .build/bin/protoc-gen-go google.golang.org/protobuf/cmd/protoc-gen-go
    GOPROXY=off {{mise}} go build -o .build/bin/protoc-gen-connect-go connectrpc.com/connect/cmd/protoc-gen-connect-go
    {{mise}} buf lint
    {{mise}} buf generate

# Lint all Go packages and validate config/ TOML files
check:
    {{mise}} golangci-lint run {{lint_sdl_tags}} ./...
    {{mise}} go run ./cmd/gaymboiii-tool config validate

# Run all Go unit tests with the race detector
test:
    {{mise}} go test -race {{go_sdl_tags}} ./...

# Detect eligible removable microSD targets (100% read-only)
sd-detect *ARGS:
    {{mise}} go run ./cmd/gaymboiii-tool sd detect --all {{ARGS}}

# Safe SD card flasher (defaults to --dry-run; requires --confirm=diskN to write)
flash *ARGS:
    {{mise}} go run ./cmd/gaymboiii-tool sd flash {{ARGS}}

# Export Go ThemePalette tokens and build Solid 2.0 Console Setup Portal + RSS Storefront bundles
build-web: setup
    {{mise}} go run ./cmd/artwork --export-web-tokens=web/src/ui/themes.generated.ts
    mkdir -p web/src/ui/fonts
    cp internal/artwork/fonts/Silkscreen-Regular.woff2 web/src/ui/fonts/Silkscreen-Regular.woff2
    cd web && test -d node_modules || {{mise}} npm ci
    cd web && {{mise}} npm run typecheck && {{mise}} npm run build

# Fetch and compile all enabled games from config/games.toml into .build/games/
build-games *ARGS:
    {{mise}} go run ./cmd/gaymboiii-tool games build {{ARGS}}

# Pack and Ed25519-sign all built games into .build/cartridges/<id>-<ver>.gbcart.tar.gz
pack-cartridges *ARGS:
    {{mise}} go run ./cmd/gaymboiii-tool cartridge pack {{ARGS}}

# Generate signed static GitHub Releases / Pages catalog in .build/catalog/
build-catalog *ARGS:
    {{mise}} go run ./cmd/gaymboiii-tool cartridge catalog {{ARGS}}

# Serve a live signed cartridge catalog on your LAN for Parent Portal remote discovery testing
serve-catalog *ARGS:
    {{mise}} go run ./cmd/gaymboiii-tool cartridge serve {{ARGS}}

# Generate a publisher Ed25519 signing keypair (outside git at ~/.config/gaymboiii/publisher.ed25519)
cartridge-keygen *ARGS:
    {{mise}} go run ./cmd/gaymboiii-tool cartridge keygen {{ARGS}}

# Run Mount Diablo natively on macOS in a 640x480 SDL2 window (Esc or SELECT+START to exit)
run-local *ARGS:
    test -f .build/games/mount-diablo/elm.js || just build-games --offline
    {{mise}} go run ./cmd/runtime --mode=elm --game=.build/games/mount-diablo/elm.js --windowed {{ARGS}}

# Build (or rebuild) the local linux/arm64 CGo + SDL2 builder image (Podman on Linux, Colima/nerdctl on macOS)
build-builder-arm64: vm-up
    {{container_cli}} build \
        --platform linux/arm64 \
        -f containers/arm64-builder.Containerfile \
        -t rg35xx-pro-arm64-builder:local \
        containers

# Build (or rebuild) the fast native x86_64 -> linux/arm64 cross-compiler image (zero QEMU on Linux x86_64)
build-cross-arm64: vm-up
    {{container_cli}} build \
        --platform linux/amd64 \
        -f containers/arm64-cross.Containerfile \
        -t rg35xx-pro-arm64-cross:local \
        containers

# Build the linux/arm64 runtime binary (Debian Bookworm glibc 2.36 + SDL2) with embedded git short SHA
build-runtime-arm64: vm-up
    mkdir -p .build/bin .build/cache/go-build-arm64
    GIT_SHA="$(git rev-parse --short HEAD 2>/dev/null || echo dev)"; \
    if [ "$(uname -s)" = "Linux" ] && [ "$(uname -m)" = "x86_64" ]; then \
        {{container_cli}} image inspect rg35xx-pro-arm64-cross:local >/dev/null 2>&1 || just build-cross-arm64; \
        {{container_cli}} run --rm \
            --platform linux/amd64 \
            -v "$(pwd)":/src \
            -v "$(pwd)/.build/cache/go-build-arm64":/go-cache \
            -v "$({{mise}} go env GOMODCACHE)":/go/pkg/mod:ro \
            -w /src \
            -e GOCACHE=/go-cache \
            -e GOMODCACHE=/go/pkg/mod \
            -e GOPROXY=off \
            rg35xx-pro-arm64-cross:local \
            go build -buildvcs=false -trimpath -ldflags "-X main.buildGitSHA=${GIT_SHA}" -o .build/bin/rg-runtime-linux-arm64 ./cmd/runtime; \
    else \
        {{container_cli}} image inspect rg35xx-pro-arm64-builder:local >/dev/null 2>&1 || just build-builder-arm64; \
        {{container_cli}} run --rm \
            --platform linux/arm64 \
            -v "$(pwd)":/src \
            -v "$(pwd)/.build/cache/go-build-arm64":/go-cache \
            -v "$({{mise}} go env GOMODCACHE)":/go/pkg/mod:ro \
            -w /src \
            -e CGO_ENABLED=1 \
            -e GOCACHE=/go-cache \
            -e GOMODCACHE=/go/pkg/mod \
            -e GOPROXY=off \
            rg35xx-pro-arm64-builder:local \
            go build -buildvcs=false -trimpath -ldflags "-X main.buildGitSHA=${GIT_SHA}" -o .build/bin/rg-runtime-linux-arm64 ./cmd/runtime; \
    fi
    file .build/bin/rg-runtime-linux-arm64

# Fetch and verify the pinned linux/arm64 Node.js 22.22.1 (V8 JIT) binary for RG35XX Pro
build-node-arm64:
    mkdir -p .build/cache .build/bin
    if [ ! -f .build/cache/node-v22.22.1-linux-arm64.tar.xz ]; then \
        curl -fL --retry 3 -o .build/cache/node-v22.22.1-linux-arm64.tar.xz.tmp \
            https://nodejs.org/dist/v22.22.1/node-v22.22.1-linux-arm64.tar.xz && \
        mv .build/cache/node-v22.22.1-linux-arm64.tar.xz.tmp .build/cache/node-v22.22.1-linux-arm64.tar.xz; \
    fi
    echo "0f3550d58d45e5d3cf7103d9e3f69937f09fe82fb5dd474c66a5d816fa58c9ee  .build/cache/node-v22.22.1-linux-arm64.tar.xz" | shasum -a 256 -c -
    if [ ! -x .build/bin/node-linux-arm64 ]; then \
        tar -xJf .build/cache/node-v22.22.1-linux-arm64.tar.xz -O node-v22.22.1-linux-arm64/bin/node > .build/bin/node-linux-arm64.tmp && \
        chmod +x .build/bin/node-linux-arm64.tmp && \
        mv .build/bin/node-linux-arm64.tmp .build/bin/node-linux-arm64; \
    fi
    file .build/bin/node-linux-arm64

# Launch the interactive cross-platform RG35XX Pro Simulator (Native Go + Linux ARM64 + muOS 2606.0)
sim *ARGS: setup
    case " {{ARGS}} " in *" --game="*|*" --game "*|*" -game="*|*" -game "*) ;; *) test -f .build/games/mount-diablo/elm.js || just build-games --offline ;; esac
    CGO_ENABLED=0 {{mise}} go run ./cmd/rgsim {{ARGS}}

# Launch the RG35XX Pro Simulator directly with any compiled Elm game bundle (elm.js)
sim-game game_path *ARGS: setup
    CGO_ENABLED=0 {{mise}} go run ./cmd/rgsim --game="{{game_path}}" {{ARGS}}

# Build the minimal SDL 2.28.5 + LD_PRELOAD librgsim_sdl2.so bridge for unmodified Linux ARM64 SDL2 apps
sim-build-shim *ARGS: vm-up
    ./scripts/build-sdl2-shim.sh {{ARGS}}

# Extract real muOS 2606.0 rootfs + bootlogo.bmp from cached .img.gz into a local image (Podman on Linux, Colima on macOS)
sim-build-muos *ARGS: vm-up
    ./scripts/build-muos-rootfs.sh {{ARGS}}

# Launch the RG35XX Pro Simulator booted directly into the real muOS 2606.0 rootfs via libSDL2 shim
sim-muos *ARGS: build-runtime-arm64 build-node-arm64 sim-build-muos sim-build-shim
    case " {{ARGS}} " in *" --game="*|*" --game "*|*" -game="*|*" -game "*) ;; *) test -f .build/games/mount-diablo/elm.js || just build-games --offline ;; esac
    CGO_ENABLED=0 {{mise}} go run ./cmd/rgsim --backend=muos-rootfs {{ARGS}}

# Run the unmodified C SDL2 demo app inside the real muOS 2606.0 rootfs via LD_PRELOAD libSDL2 shim
sim-sdl2-demo *ARGS: sim-build-muos sim-build-shim
    CGO_ENABLED=0 {{mise}} go run ./cmd/rgsim --backend=muos-rootfs --cmd="/opt/rgsim/sdl2-demo" {{ARGS}}

# Headless linux/arm64 Mount Diablo simulation inside a 1GB RAM-capped container
sim-linux: build-runtime-arm64 build-node-arm64
    test -f .build/games/mount-diablo/elm.js || just build-games --offline
    {{container_cli}} run --rm \
        --platform linux/arm64 \
        --cpus=4 \
        --memory=1g \
        -v "$(pwd)":/src:ro \
        -e SDL_VIDEODRIVER=dummy \
        -e SDL_AUDIODRIVER=dummy \
        rg35xx-pro-arm64-builder:local \
        sh -eu -c 'mkdir -p /tmp/app/bin /tmp/app/games/mount-diablo && cp /src/.build/bin/rg-runtime-linux-arm64 /tmp/app/rg-runtime && cp /src/.build/bin/node-linux-arm64 /tmp/app/bin/node && cp /src/runtime/mux_launch.sh /tmp/app/mux_launch.sh && cp /src/.build/games/mount-diablo/elm.js /tmp/app/games/mount-diablo/elm.js && chmod +x /tmp/app/rg-runtime /tmp/app/bin/node /tmp/app/mux_launch.sh && ldd /tmp/app/rg-runtime && sh /tmp/app/mux_launch.sh /tmp/app --frames=120'

# Deploy runtime + Node V8 JIT + signed cartridges to a mounted muOS MustardOS card (never deletes saves/)
deploy volume="/Volumes/MustardOS" app_name="Mount Diablo": build-runtime-arm64 build-node-arm64
    just build-games --offline
    just pack-cartridges
    test -d "{{volume}}/MUOS" || (echo "error: {{volume}}/MUOS not found — finish muOS first-boot Install and mount Kingston card first" >&2 && exit 1)
    mkdir -p "{{volume}}/MUOS/application/{{app_name}}/bin" "{{volume}}/MUOS/gaymboiii/cartridges" "{{volume}}/MUOS/gaymboiii/saves" "{{volume}}/MUOS/gaymboiii/config"
    COPYFILE_DISABLE=1 cp .build/bin/rg-runtime-linux-arm64 "{{volume}}/MUOS/application/{{app_name}}/rg-runtime"
    COPYFILE_DISABLE=1 cp .build/bin/node-linux-arm64 "{{volume}}/MUOS/application/{{app_name}}/bin/node"
    COPYFILE_DISABLE=1 cp runtime/mux_launch.sh "{{volume}}/MUOS/application/{{app_name}}/mux_launch.sh"
    {{mise}} go run ./cmd/gaymboiii-tool cartridge install --data-dir="{{volume}}/MUOS/gaymboiii" .build/cartridges/*.gbcart.tar.gz
    chmod +x "{{volume}}/MUOS/application/{{app_name}}/rg-runtime" "{{volume}}/MUOS/application/{{app_name}}/bin/node" "{{volume}}/MUOS/application/{{app_name}}/mux_launch.sh"
    rm -f "{{volume}}/MUOS/application/{{app_name}}"/._* "{{volume}}/MUOS/application/{{app_name}}/bin"/._*
    ls -la "{{volume}}/MUOS/application/{{app_name}}/" "{{volume}}/MUOS/gaymboiii/cartridges/"

# Generate 640x480 Silkscreen boot screen artwork (BMP + PNG preview) via cmd/artwork
artwork *ARGS:
    {{mise}} go run ./cmd/artwork {{ARGS}}

# Generate Stage 5 offline lockdown, direct-boot, and custom 640x480 bootlogo.bmp overlay bundle
build-overlay *ARGS:
    {{mise}} go run ./cmd/gaymboiii-tool overlay build {{ARGS}}

# Verify Stage 5 overlay apply.sh, verify.sh, and revert.sh against the real muOS 2606.0 rootfs
test-overlay-muos: build-overlay sim-build-muos
    {{container_cli}} run --rm \
        --platform linux/arm64 \
        -v "$(pwd)/.build/overlay":/mnt/mmc/MUOS/overlay:ro \
        rg35xx-pro-muos-rootfs:local \
        sh -eu -c 'mkdir -p /mnt/mmc/MUOS/init /mnt/boot && echo STOCK > /mnt/boot/bootlogo.bmp && RG_OVERLAY_DIR=/mnt/mmc/MUOS/overlay sh /mnt/mmc/MUOS/overlay/apply.sh && sh /mnt/mmc/MUOS/overlay/verify.sh && sh /mnt/mmc/MUOS/overlay/revert.sh && grep -q "^0$" /opt/muos/kiosk/enable && echo "MUOS OVERLAY E2E PASS"'

# Deploy Stage 5 offline lockdown + direct-boot + bootlogo.bmp installer to a mounted MustardOS card (gift card: ADB off)
deploy-overlay volume="/Volumes/MustardOS": build-overlay
    test -d "{{volume}}/MUOS" || (echo "error: {{volume}}/MUOS not found — mount Kingston card first" >&2 && exit 1)
    mkdir -p "{{volume}}/MUOS/overlay" "{{volume}}/MUOS/init" "{{volume}}/MUOS/application/Apply Lockdown" "{{volume}}/MUOS/theme/MustardOS/640x480/image"
    COPYFILE_DISABLE=1 cp .build/overlay/bootlogo.bmp "{{volume}}/MUOS/overlay/bootlogo.bmp"
    COPYFILE_DISABLE=1 cp .build/overlay/bootlogo.png "{{volume}}/MUOS/overlay/bootlogo.png"
    COPYFILE_DISABLE=1 cp .build/overlay/shutdown.png "{{volume}}/MUOS/overlay/shutdown.png"
    COPYFILE_DISABLE=1 cp .build/overlay/reboot.png "{{volume}}/MUOS/overlay/reboot.png"
    COPYFILE_DISABLE=1 cp .build/overlay/bootlogo.png "{{volume}}/MUOS/theme/MustardOS/640x480/image/bootlogo.png"
    COPYFILE_DISABLE=1 cp .build/overlay/shutdown.png "{{volume}}/MUOS/theme/MustardOS/640x480/image/shutdown.png"
    COPYFILE_DISABLE=1 cp .build/overlay/reboot.png "{{volume}}/MUOS/theme/MustardOS/640x480/image/reboot.png"
    COPYFILE_DISABLE=1 cp .build/overlay/apply.sh "{{volume}}/MUOS/overlay/apply.sh"
    COPYFILE_DISABLE=1 cp .build/overlay/verify.sh "{{volume}}/MUOS/overlay/verify.sh"
    COPYFILE_DISABLE=1 cp .build/overlay/revert.sh "{{volume}}/MUOS/overlay/revert.sh"
    COPYFILE_DISABLE=1 cp .build/overlay/00-rg35xx-offline.sh "{{volume}}/MUOS/overlay/00-rg35xx-offline.sh"
    COPYFILE_DISABLE=1 cp .build/overlay/apply_mux_launch.sh "{{volume}}/MUOS/application/Apply Lockdown/mux_launch.sh"
    rm -f "{{volume}}/MUOS/overlay"/._* "{{volume}}/MUOS/application/Apply Lockdown"/._* "{{volume}}/MUOS/theme/MustardOS/640x480/image"/._*
    ls -la "{{volume}}/MUOS/overlay/"

# Deploy Stage 5 overlay WITH USB ADB enabled (for Black dev card KC#1 only!)
deploy-overlay-dev volume="/Volumes/MustardOS":
    just build-overlay --dev-adb
    test -d "{{volume}}/MUOS" || (echo "error: {{volume}}/MUOS not found — mount Kingston dev card first" >&2 && exit 1)
    mkdir -p "{{volume}}/MUOS/overlay" "{{volume}}/MUOS/init" "{{volume}}/MUOS/application/Apply Lockdown" "{{volume}}/MUOS/theme/MustardOS/640x480/image"
    COPYFILE_DISABLE=1 cp .build/overlay/bootlogo.bmp "{{volume}}/MUOS/overlay/bootlogo.bmp"
    COPYFILE_DISABLE=1 cp .build/overlay/bootlogo.png "{{volume}}/MUOS/overlay/bootlogo.png"
    COPYFILE_DISABLE=1 cp .build/overlay/shutdown.png "{{volume}}/MUOS/overlay/shutdown.png"
    COPYFILE_DISABLE=1 cp .build/overlay/reboot.png "{{volume}}/MUOS/overlay/reboot.png"
    COPYFILE_DISABLE=1 cp .build/overlay/bootlogo.png "{{volume}}/MUOS/theme/MustardOS/640x480/image/bootlogo.png"
    COPYFILE_DISABLE=1 cp .build/overlay/shutdown.png "{{volume}}/MUOS/theme/MustardOS/640x480/image/shutdown.png"
    COPYFILE_DISABLE=1 cp .build/overlay/reboot.png "{{volume}}/MUOS/theme/MustardOS/640x480/image/reboot.png"
    COPYFILE_DISABLE=1 cp .build/overlay/apply.sh "{{volume}}/MUOS/overlay/apply.sh"
    COPYFILE_DISABLE=1 cp .build/overlay/verify.sh "{{volume}}/MUOS/overlay/verify.sh"
    COPYFILE_DISABLE=1 cp .build/overlay/revert.sh "{{volume}}/MUOS/overlay/revert.sh"
    COPYFILE_DISABLE=1 cp .build/overlay/00-rg35xx-offline.sh "{{volume}}/MUOS/overlay/00-rg35xx-offline.sh"
    COPYFILE_DISABLE=1 cp .build/overlay/apply_mux_launch.sh "{{volume}}/MUOS/application/Apply Lockdown/mux_launch.sh"
    rm -f "{{volume}}/MUOS/overlay"/._* "{{volume}}/MUOS/application/Apply Lockdown"/._* "{{volume}}/MUOS/theme/MustardOS/640x480/image"/._*
    ls -la "{{volume}}/MUOS/overlay/"

# Install dark-purple GAYMBOIII shutdown/reboot/boot PNG splashes onto a mounted MustardOS SD card
deploy-splashes volume="/Volumes/MustardOS": build-overlay
    test -d "{{volume}}/MUOS" || (echo "error: {{volume}}/MUOS not found — mount Kingston card first" >&2 && exit 1)
    mkdir -p "{{volume}}/MUOS/theme/MustardOS/640x480/image"
    COPYFILE_DISABLE=1 cp .build/overlay/bootlogo.png "{{volume}}/MUOS/theme/MustardOS/640x480/image/bootlogo.png"
    COPYFILE_DISABLE=1 cp .build/overlay/shutdown.png "{{volume}}/MUOS/theme/MustardOS/640x480/image/shutdown.png"
    COPYFILE_DISABLE=1 cp .build/overlay/reboot.png "{{volume}}/MUOS/theme/MustardOS/640x480/image/reboot.png"
    rm -f "{{volume}}/MUOS/theme/MustardOS/640x480/image"/._*
    ls -la "{{volume}}/MUOS/theme/MustardOS/640x480/image/"

# Push dark-purple GAYMBOIII shutdown/reboot/boot PNG splashes directly to Black dev RG35XX Pro over USB ADB
deploy-splashes-adb: build-overlay
    {{adb}} get-state >/dev/null
    {{adb}} shell "mkdir -p /mnt/mmc/MUOS/theme/MustardOS/640x480/image"
    {{adb}} push .build/overlay/bootlogo.png /mnt/mmc/MUOS/theme/MustardOS/640x480/image/bootlogo.png
    {{adb}} push .build/overlay/shutdown.png /mnt/mmc/MUOS/theme/MustardOS/640x480/image/shutdown.png
    {{adb}} push .build/overlay/reboot.png /mnt/mmc/MUOS/theme/MustardOS/640x480/image/reboot.png
    {{adb}} shell "sync"
    echo "Deployed dark-purple GAYMBOIII shutdown/reboot/boot splashes over ADB!"

# Check ADB USB connection and muOS USB gadget status on dev RG35XX Pro
adb-status:
    {{adb}} devices -l
    {{adb}} shell "/opt/muos/script/system/usb_gadget.sh status"

# Push updated linux/arm64 runtime + signed cartridges directly to dev RG35XX Pro over USB ADB and restart it
deploy-adb app_name="Mount Diablo": build-runtime-arm64
    just build-games --offline
    just pack-cartridges
    rm -rf .build/stage-adb
    {{mise}} go run ./cmd/gaymboiii-tool cartridge install --data-dir=.build/stage-adb .build/cartridges/*.gbcart.tar.gz
    {{adb}} get-state >/dev/null
    {{adb}} shell "mkdir -p '/mnt/mmc/MUOS/application/{{app_name}}' /mnt/mmc/MUOS/gaymboiii/cartridges /mnt/mmc/MUOS/gaymboiii/saves /mnt/mmc/MUOS/gaymboiii/config"
    {{adb}} push .build/bin/rg-runtime-linux-arm64 "/mnt/mmc/MUOS/application/{{app_name}}/rg-runtime"
    {{adb}} push runtime/mux_launch.sh "/mnt/mmc/MUOS/application/{{app_name}}/mux_launch.sh"
    for cdir in .build/stage-adb/cartridges/*; do \
        [ -d "$cdir" ] || continue; \
        cid="$(basename "$cdir")"; \
        {{adb}} shell "rm -rf '/mnt/mmc/MUOS/gaymboiii/cartridges/$cid' && mkdir -p '/mnt/mmc/MUOS/gaymboiii/cartridges/$cid'"; \
        {{adb}} push "$cdir/." "/mnt/mmc/MUOS/gaymboiii/cartridges/$cid/"; \
    done
    {{adb}} shell "chmod +x '/mnt/mmc/MUOS/application/{{app_name}}/rg-runtime' '/mnt/mmc/MUOS/application/{{app_name}}/mux_launch.sh' && sync && (pkill -9 rg-runtime || true)"
    echo "Deployed signed cartridges over ADB and restarted GAYMBOIII Library!"

# Run the GAYMBOIII Game Library Browser locally in a 640x480 window
library-local *ARGS:
    test -f .build/games/mount-diablo/elm.js || just build-games --offline
    {{mise}} go run ./cmd/runtime --mode=launcher --data-dir=.build/gaymboiii --games-dir=.build/games --windowed {{ARGS}}

# Run the on-device Blind A/B Audio Test live on the Black dev RG35XX Pro over USB ADB
audio-ab-adb app_name="Mount Diablo": build-runtime-arm64
    {{adb}} get-state >/dev/null
    {{adb}} push .build/bin/rg-runtime-linux-arm64 "/mnt/mmc/MUOS/application/{{app_name}}/rg-runtime"
    {{adb}} push runtime/mux_launch.sh "/mnt/mmc/MUOS/application/{{app_name}}/mux_launch.sh"
    {{adb}} shell "chmod +x '/mnt/mmc/MUOS/application/{{app_name}}/rg-runtime' '/mnt/mmc/MUOS/application/{{app_name}}/mux_launch.sh' && rm -f /mnt/mmc/MUOS/log/audio-ab-results.txt && printf 'audio-ab' > /tmp/rg-runtime-next-mode && sync && (pkill -9 rg-runtime || true)"
    echo "Blind A/B Audio Test launched on handheld! Run 'just audio-ab-results' after finishing."

# Fetch the saved Blind A/B Audio Test results from the Black dev RG35XX Pro over USB ADB
audio-ab-results:
    {{adb}} get-state >/dev/null
    {{adb}} shell "cat /mnt/mmc/MUOS/log/audio-ab-results.txt"

# Run the Blind A/B Audio Test locally on macOS in a 640x480 window
audio-ab-local *ARGS:
    {{mise}} go run ./cmd/runtime --mode=audio-ab --windowed {{ARGS}}

# Ensure linux/arm64 container runtime is ready (native Podman on Linux, Colima vz VM on macOS)
vm-up: setup
    if [ "$(uname -s)" = "Linux" ]; then \
        command -v podman >/dev/null || (echo "error: podman not found on PATH" >&2 && exit 1); \
    else \
        {{mise}} colima start \
            --profile {{colima_profile}} \
            --runtime containerd \
            --arch aarch64 \
            --vm-type vz \
            --cpu 4 \
            --memory 2 \
            --disk 20; \
    fi

# Show status of the container runtime (Podman on Linux, Colima VM on macOS)
vm-status: setup
    if [ "$(uname -s)" = "Linux" ]; then podman info --format '{{{{.Host.Arch}}}} ({{{{.Version.Version}}}})'; else {{mise}} colima status --profile {{colima_profile}}; fi

# Stop the rg35xx-pro Colima VM (no-op on Linux Podman)
vm-down: setup
    if [ "$(uname -s)" = "Linux" ]; then echo "Using native rootless Podman (no VM to stop)."; else {{mise}} colima stop --profile {{colima_profile}}; fi

# Smoke-test a 1GB RAM-capped linux/arm64 container (mirrors RG35XX Pro limits)
sim-smoke: vm-up
    {{container_cli}} run --rm \
        --platform linux/arm64 \
        --cpus=4 \
        --memory=1g \
        mirror.gcr.io/library/alpine:3.21 sh -c 'uname -a && free -m'

# Remove local build artifacts and caches
clean:
    rm -rf .build
