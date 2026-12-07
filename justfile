# rg35xx-pro - every command runs inside the mise toolchain (see mise.toml).

set shell := ["bash", "-euo", "pipefail", "-c"]

mise := "mise exec --"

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

# Remove local build artifacts and caches
clean:
    rm -rf .build
