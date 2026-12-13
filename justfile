# rg35xx-pro - every command runs inside the mise toolchain (see mise.toml).

set shell := ["bash", "-euo", "pipefail", "-c"]

mise := "mise exec --"
colima_profile := "rg35xx-pro"
docker_ctx := "colima-rg35xx-pro"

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
    {{mise}} docker --version

# Start dedicated Apple Silicon (vz) linux/arm64 Colima VM for builds & simulation
vm-up: setup
    {{mise}} colima start \
        --profile {{colima_profile}} \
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
    {{mise}} docker --context {{docker_ctx}} run --rm \
        --platform linux/arm64 \
        --cpus=4 \
        --memory=1g \
        --memory-swap=1g \
        alpine:3.21 sh -c 'uname -a && free -m'

# Remove local build artifacts and caches
clean:
    rm -rf .build
