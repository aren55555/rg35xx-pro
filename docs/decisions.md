# Architecture & Planning Decisions

Key design decisions locked in during project planning (2026-12-11) ahead of the **Christmas 2026 V1** target.

## 1. Execution Order: Hardware Recon Before Native Runtime
- **Decision:** After building Phase 0's safe SD tooling (`gaymboiii-tool`), immediately flash **muOS** onto **Kingston Card #1** and boot the **Black** dev RG35XX Pro (Phase 1) before building the native Mount Diablo runtime (Phase 2).
- **Why:** Both RG35XX Pro units and both spare Kingston 64GB cards are already in hand. Inspecting the real device under muOS first gives us exact facts (`libSDL2.so` path/version, glibc version, SDL env vars from `mux_launch.sh`, gamepad button/axis mappings, Wi-Fi & Bluetooth kernel modules, and `MUOS/init/` behavior) in `docs/device-facts.md`—avoiding guesswork and rework when building and cross-compiling the runtime.

## 2. Base OS: Official muOS (`RG35XXPRO`) + Thin Overlay
- **Decision:** Use the official **muOS (MustardOS)** `.img.gz` release for `RG35XXPRO` (`muos.dev/release/current`) as a pinned base image (URL + SHA-256 in `config/device.toml`), layered with a thin declarative overlay.
- **Why:** Reuses battle-tested H700 kernel, display, audio, Mini-HDMI, and gamepad drivers while keeping our repo focused on games and UX.
- **Integration hooks researched from muOS docs:**
  - `MUOS/init/` (`user_init` scripts) for boot-time initialization from the user/exFAT partition.
  - `mux_launch.sh` / `.muxapp` application runner convention for CPU governor, `$HOME`, and SDL environment setup.
  - Built-in **Kiosk mode** to hide Wi-Fi, web services, settings, and recovery UI—layered on top of OS-level radio disabling.

## 3. Strict V1 Scope (Christmas 2026): 100% Offline, Single-Game Direct Boot
- **Decision:** V1 boots directly into **Mount Diablo** with **both Wi-Fi and Bluetooth disabled at the OS level** (`wifi_enabled = false`, `bluetooth_enabled = false` in `config/device.toml`) plus muOS Kiosk lockdown.
- **Why:** Maximizes reliability and offline guarantees for the Christmas gift deadline while keeping Bluetooth independently toggleable in `config/device.toml` for post-V1 wireless TV co-op controllers over Mini-HDMI, and keeping the Game Picker + additional math/co-op games cleanly scoped to Phase 4.

## 4. Native Runtime Cross-Compilation: Spike-First (`goja` + `purego` vs. CGo/QuickJS)
- **Decision:** Do not hard-commit to CGo or zero-CGo until we run a quick Phase 2 spike:
  1. Inspect muOS's `libSDL2.so` and glibc on the Black dev unit (Phase 1).
  2. Benchmark pure-Go `goja` running Mount Diablo's compiled Elm JS output (`elm make --optimize`) against the 16.6ms/frame (60fps) ARM Cortex-A53 budget.
- **Preference:** If `goja` leaves comfortable 60fps headroom, use **zero-CGo Go** (`goja` + `purego` dynamic `dlopen` of `libSDL2`) so `GOOS=linux GOARCH=arm64 CGO_ENABLED=0 go build` works natively on macOS with zero C cross-toolchain friction. If `goja` is too tight for Cortex-A53, switch to **CGo (`QuickJS` + SDL2)** via a reproducible Linux ARM64 cross-toolchain (Colima containerd/Zig).

## 5. Stock OEM Card Protection & Read-Only Snapshot
- **Decision:** Never write to either stock OEM TF1 card. Retain a read-only metadata snapshot in [`docs/oem-card-snapshot/`](./oem-card-snapshot/README.md) (including real `diskutil -plist` fixtures) and enforce a **stock-OEM-card refusal rule** in `internal/disk` so `gaymboiii-tool` automatically refuses disks exhibiting Anbernic's `Volumn` / 7-partition OEM layout.
- **Why:** Catching an accidentally inserted OEM card in code guarantees zero risk of losing a factory fallback card. Full raw `.img.zst` backups (~28–33 GiB) remain local outside Git.

## 6. Custom OS Strategy: Full Level 3 in Go on muOS (Path 1) + Staged Validation
- **Decision:** Ship Christmas 2026 on **Path 1 + Full Level 3 in Go** (see [`custom-os-options.html`](./custom-os-options.html)):
  - **Layers 1–3 (hidden foundation):** Pinned official muOS (`RG35XXPRO`) handles U-Boot/RAM, IPS panel, Mini-HDMI, audio, dual sticks, and AXP717 battery/charging/sleep.
  - **Level 1 + 2 (branding & lockdown):** Custom `bootlogo.bmp` + `MUOS/init/` / `mux_launch.sh` + OS-level Wi-Fi/BT disable + Kiosk lock.
  - **Full Level 3 (our Go binary):** Owns 100% of the fullscreen UX—direct-booting Mount Diablo for Christmas, and evolving into our own custom Go Game Picker, HUD, and games afterward (with zero C/LVGL work).
- **Staged de-risking:** Insert an explicit **Stage 2 "Hello Pixels" hardware smoke test** right after Stage 1 muOS boot—proving ARM64 cross-compile, SDL2 video/audio, and gamepad input on the Black dev unit on Day 2–3 *before* writing the full Mount Diablo runtime.
- **Long-term upgrade path:** Because our entire Level 3 Go OS/runtime is self-contained, we can swap out muOS's Layer 3 rootfs for a tiny (~40 MB) **Tier B Buildroot/Go-as-init** appliance image in 2027 without rewriting any game or UI code.

## 7. Local Dev & Linux ARM64 Simulation via Colima (`mise` + `just`)
- **Decision:** Pin `colima` and `lima` in `mise.toml` (100% FOSS/CNCF stack: Colima `--runtime containerd` + `colima nerdctl`, zero Docker binaries or daemons) and expose all VM/simulation operations through `just` recipes (`just vm-up`, `just vm-status`, `just vm-down`, `just sim-smoke`, and Stage 2's `just sim-linux`) using a dedicated `rg35xx-pro` Colima profile on Apple's native Virtualization.framework (`--vm-type vz --arch aarch64`).
- **Dual local testing model:**
  - **Native macOS SDL2 (`just run-local`):** Metal hardware-accelerated 60fps window, CoreAudio chiptune audio, and live gamepad/keyboard iteration.
  - **Colima `linux/arm64` simulator (`just sim-linux`):** Native-speed (zero CPU emulation) verification of the exact `linux/arm64` binary, glibc/`libSDL2.so` ABI, BusyBox POSIX boot scripts, and 1 GB RAM cap (`--memory=1g --cpus=4`), plus fast Linux `arm64` CGo/Buildroot builds.
  - **Real Black RG35XX Pro:** Final hardware gate for Cortex-A53 60fps headroom, physical controls, AXP717 power/sleep, and Mini-HDMI.
