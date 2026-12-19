# rg35xx-pro - every command runs inside the mise toolchain (see mise.toml).

set shell := ["bash", "-euo", "pipefail", "-c"]

mise := "mise exec --"
colima_profile := "rg35xx-pro"
nerdctl := mise + " colima --profile " + colima_profile + " nerdctl --"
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
    {{mise}} just --version
    {{mise}} colima version
    {{mise}} limactl --version

# Lint all Go packages and validate config/ TOML files
check:
    {{mise}} golangci-lint run {{lint_sdl_tags}} ./...
    {{mise}} go run ./cmd/rgtool config validate

# Run all Go unit tests with the race detector
test:
    {{mise}} go test -race {{go_sdl_tags}} ./...

# Detect eligible removable microSD targets (100% read-only)
sd-detect *ARGS:
    {{mise}} go run ./cmd/rgtool sd detect --all {{ARGS}}

# Safe SD card flasher (defaults to --dry-run; requires --confirm=diskN to write)
flash *ARGS:
    {{mise}} go run ./cmd/rgtool sd flash {{ARGS}}

# Fetch and compile all enabled games from config/games.toml into .build/games/
build-games *ARGS:
    {{mise}} go run ./cmd/rgtool games build {{ARGS}}

# Run Mount Diablo natively on macOS in a 640x480 SDL2 window (Esc or SELECT+START to exit)
run-local *ARGS:
    test -f .build/games/mount-diablo/elm.js || just build-games --offline
    {{mise}} go run ./cmd/runtime --mode=elm --game=.build/games/mount-diablo/elm.js --windowed {{ARGS}}

# Build (or rebuild) the local linux/arm64 CGo + SDL2 builder image in Colima (containerd)
build-builder-arm64: vm-up
    {{nerdctl}} build \
        --platform linux/arm64 \
        -f containers/arm64-builder.Containerfile \
        -t rg35xx-pro-arm64-builder:local \
        containers

# Build the linux/arm64 runtime binary inside Colima (Debian Bookworm glibc 2.36 + SDL2 + QuickJS)
build-runtime-arm64: vm-up
    mkdir -p .build/bin
    {{nerdctl}} image inspect rg35xx-pro-arm64-builder:local >/dev/null 2>&1 || just build-builder-arm64
    {{nerdctl}} run --rm \
        --platform linux/arm64 \
        -v "$(pwd)":/src \
        -v "$({{mise}} go env GOMODCACHE)":/go/pkg/mod:ro \
        -w /src \
        -e CGO_ENABLED=1 \
        -e GOCACHE=/tmp/go-build \
        -e GOMODCACHE=/go/pkg/mod \
        -e GOPROXY=off \
        rg35xx-pro-arm64-builder:local \
        go build -buildvcs=false -trimpath -o .build/bin/rg-runtime-linux-arm64 ./cmd/runtime
    file .build/bin/rg-runtime-linux-arm64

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

# Extract real muOS 2606.0 rootfs + bootlogo.bmp from cached .img.gz into Colima
sim-build-muos *ARGS: vm-up
    ./scripts/build-muos-rootfs.sh {{ARGS}}

# Launch the RG35XX Pro Simulator booted directly into the real muOS 2606.0 rootfs via libSDL2 shim
sim-muos *ARGS: build-runtime-arm64 sim-build-muos sim-build-shim
    case " {{ARGS}} " in *" --game="*|*" --game "*|*" -game="*|*" -game "*) ;; *) test -f .build/games/mount-diablo/elm.js || just build-games --offline ;; esac
    CGO_ENABLED=0 {{mise}} go run ./cmd/rgsim --backend=muos-rootfs {{ARGS}}

# Run the unmodified C SDL2 demo app inside the real muOS 2606.0 rootfs via LD_PRELOAD libSDL2 shim
sim-sdl2-demo *ARGS: sim-build-muos sim-build-shim
    CGO_ENABLED=0 {{mise}} go run ./cmd/rgsim --backend=muos-rootfs --cmd="/opt/rgsim/sdl2-demo" {{ARGS}}

# Headless linux/arm64 Mount Diablo simulation inside a 1GB RAM-capped Colima container
sim-linux: build-runtime-arm64
    test -f .build/games/mount-diablo/elm.js || just build-games --offline
    {{nerdctl}} run --rm \
        --platform linux/arm64 \
        --cpus=4 \
        --memory=1g \
        --memory-swap=1g \
        -v "$(pwd)":/src:ro \
        -e SDL_VIDEODRIVER=dummy \
        -e SDL_AUDIODRIVER=dummy \
        rg35xx-pro-arm64-builder:local \
        sh -eu -c 'mkdir -p /tmp/app/games/mount-diablo && cp /src/.build/bin/rg-runtime-linux-arm64 /tmp/app/rg-runtime && cp /src/runtime/mux_launch.sh /tmp/app/mux_launch.sh && cp /src/.build/games/mount-diablo/elm.js /tmp/app/games/mount-diablo/elm.js && chmod +x /tmp/app/rg-runtime /tmp/app/mux_launch.sh && ldd /tmp/app/rg-runtime && sh /tmp/app/mux_launch.sh /tmp/app --frames=120'

# Deploy Mount Diablo + linux/arm64 runtime to a mounted muOS MustardOS card (never deletes saves/)
deploy volume="/Volumes/MustardOS" app_name="Mount Diablo": build-runtime-arm64
    test -f .build/games/mount-diablo/elm.js || just build-games --offline
    test -d "{{volume}}/MUOS" || (echo "error: {{volume}}/MUOS not found — finish muOS first-boot Install and mount Kingston card first" >&2 && exit 1)
    mkdir -p "{{volume}}/MUOS/application/{{app_name}}/games/mount-diablo"
    COPYFILE_DISABLE=1 cp .build/bin/rg-runtime-linux-arm64 "{{volume}}/MUOS/application/{{app_name}}/rg-runtime"
    COPYFILE_DISABLE=1 cp runtime/mux_launch.sh "{{volume}}/MUOS/application/{{app_name}}/mux_launch.sh"
    COPYFILE_DISABLE=1 cp .build/games/mount-diablo/elm.js "{{volume}}/MUOS/application/{{app_name}}/games/mount-diablo/elm.js"
    COPYFILE_DISABLE=1 cp .build/games/mount-diablo/manifest.json "{{volume}}/MUOS/application/{{app_name}}/games/mount-diablo/manifest.json"
    chmod +x "{{volume}}/MUOS/application/{{app_name}}/rg-runtime" "{{volume}}/MUOS/application/{{app_name}}/mux_launch.sh"
    rm -f "{{volume}}/MUOS/application/{{app_name}}"/._* "{{volume}}/MUOS/application/{{app_name}}/games/mount-diablo"/._*
    ls -la "{{volume}}/MUOS/application/{{app_name}}/"

# Start dedicated Apple Silicon (vz) linux/arm64 Colima VM (containerd runtime) for builds & simulation
vm-up: setup
    {{mise}} colima start \
        --profile {{colima_profile}} \
        --runtime containerd \
        --arch aarch64 \
        --vm-type vz \
        --cpu 4 \
        --memory 2 \
        --disk 20

# Show status of the rg35xx-pro Colima VM
vm-status: setup
    {{mise}} colima status --profile {{colima_profile}}

# Stop the rg35xx-pro Colima VM
vm-down: setup
    {{mise}} colima stop --profile {{colima_profile}}

# Smoke-test a 1GB RAM-capped linux/arm64 container inside Colima (mirrors RG35XX Pro limits)
sim-smoke: vm-up
    {{nerdctl}} run --rm \
        --platform linux/arm64 \
        --cpus=4 \
        --memory=1g \
        --memory-swap=1g \
        mirror.gcr.io/library/alpine:3.21 sh -c 'uname -a && free -m'

# Remove local build artifacts and caches
clean:
    rm -rf .build
