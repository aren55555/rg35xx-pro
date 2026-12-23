# rg35xx-pro (`GAYMBOIII`)

A self-contained, 100% offline, reproducible custom handheld platform for the **Anbernic RG35XX Pro**—built on pinned **MustardOS (muOS) 2606.0 Andromeda (`db2a3bd0`)** with a native Go + SDL2 runtime, embedded V8 JIT Elm game host, custom dark-purple Silkscreen boot artwork, native Volume HUD, `M` System Menu, and an interactive cross-platform hardware simulator.

Currently ships [Mount Diablo](https://github.com/aren55555/diablo-game) booting directly on power-on, designed to expand into a multi-game library (`config/games.toml`) and native-compiled games ([docs/plans/native-elm-games.md](docs/plans/native-elm-games.md)).

---

## What We Built & Verified

| Stage | Milestone | Verification Status |
| --- | --- | --- |
| **Stage 0** | Repo scaffold (`mise.toml`, `justfile`, `config/*.toml`) & safe `gaymboiii-tool sd detect` / `sd flash` | **Verified** — unit-tested against real OEM card `diskutil -plist` fixtures; hard-refuses APFS, internal, oversized, and stock OEM cards |
| **Stage 1** | Stock-safe muOS 2606.0 flash & live RG35XX Pro recon ([docs/device-facts.md](docs/device-facts.md)) | **Verified on Black + Teal units** — exact `8,769,240,576`-byte flash, first-boot exFAT install, live `glibc 2.44` + SDL 2.28.5 + PipeWire + `muOS-Keys` capture |
| **Stage 2** | Native Go + SDL2 "Hello Pixels" smoke test (`cmd/runtime --mode=smoke`) | **Verified on Black unit** — `61.6 FPS` over 1,906 frames, live audio + `muOS-Keys` controller |
| **Stage 3** | Native Elm runtime (`internal/elmhost`, `internal/renderer`, `internal/audio`) + interactive RG35XX Pro Simulator (`cmd/rgsim`, `LD_PRELOAD` `libSDL2` bridge) | **Verified on macOS, Colima `containerd` (`nerdctl`), & real muOS rootfs** — 169 sprites, 4 chiptune tracks, 28 SFX, 12 character voices, extensible `elm-canvas-v1` flags/audio banks/12-button pads |
| **Stage 4** | Mount Diablo live on RG35XX Pro (Node.js 22.22.1 V8 JIT worker + Frame-0 loading splash + adaptive 80ms zero-underrun audio + native Volume HUD + `M` System Menu) | **Verified on Black + Teal units** — upgraded from QuickJS (`36.1s` boot, `13.2 FPS`) to V8 JIT (`2.3s` warm boot, `50–57 FPS`), adaptive 80ms PipeWire buffer, instant Frame-0 splash |
| **Stage 5** | 100% offline lockdown (Wi-Fi + Bluetooth disabled at OS/driver/kiosk/wake level), direct boot into Mount Diablo, `bat_alpha=0` HUD hide, and standalone Silkscreen `GAYMBOIII` artwork generator (`cmd/artwork`) | **Verified on Black + Teal units** — live `MUOS/log/offline-verify.log` confirms `board/network=0`, `board/bluetooth=0`, `kiosk/enable=1`, zero `wlan0`, `sunxi-bt` soft-blocked, zero wireless/BT kernel modules or daemons; sleep/wake verified |
| **Stage 6** | Clean gift-card reproduction from scratch on **Kingston Card #2** in the **Transparent Teal** unit | **Verified on Transparent Teal unit** — fresh `just flash` → muOS Install → `just deploy` + `just deploy-overlay` → `Apply Lockdown` → purple `GAYMBOIII` boot splash straight into Mount Diablo |

---

## Handheld Controls & Chords

| Control | Action |
| --- | --- |
| **D-Pad / Left Stick / A / B / X / Y / START** | In-game controls |
| **Tap `M` (Menu)** | Pause game & open native dark-purple **`GAYMBOIII` System Menu** (live Battery `%`, Resume, Restart, Volume, Brightness, Sleep, Power Off). Holding `M` with another button (e.g., `M + Vol+/-`) is ignored so muOS hotkeys keep working. |
| **Volume `+` / `-` rocker** | Adjusts PipeWire volume and pops up the native dark-purple Volume HUD (`MUTE` / `XX%` / `MAX`) |
| **Brief `Power` tap** | Sleep / wake cleanly back into the game (radios remain off on wake) |
| **`L1 + R1 + SELECT + START`** | Adult Kiosk exit chord back to muOS menu (`SELECT + START` is locked during Kiosk direct-boot) |

---

## Quick Command Reference (`justfile`)

All tool versions are pinned in [`mise.toml`](mise.toml) (`go`, `golangci-lint`, `just`, `colima`, `lima`, `node`, `@lydell/elm` — zero Docker dependency; builds use Colima `--runtime containerd` + `nerdctl`).

```bash
# Verify toolchain, lint all packages, validate TOML configs, and run all tests with -race
just doctor
just check
just test

# Build games from config/games.toml and generate 640x480 Silkscreen GAYMBOIII artwork
just build-games --offline
just artwork

# Local development & simulation on macOS
just run-local                     # Native 640x480 SDL2 window (Esc or SELECT+START to exit)
just sim                           # Interactive RG35XX Pro web simulator (Native Go backend)
just sim-game path/to/elm.js       # Simulate any elm-canvas-v1 bundle
just sim-linux                     # 120-frame linux/arm64 simulation in 1GB RAM-capped container

# Safe microSD flashing & deployment (defaults to --dry-run; requires --confirm=diskN)
just sd-detect                     # 100% read-only eligible microSD detection
just flash                         # Dry-run SHA-256 verification of pinned muOS .img.gz
just flash --confirm=diskN         # Stream-flash verified .img.gz to spare Kingston card
just deploy                        # Deploy linux/arm64 runtime + pinned Node V8 + Mount Diablo
just deploy-overlay                # Deploy Stage 5 offline lockdown + direct-boot + GAYMBOIII bootlogo
```

---

## Build & Distribute Your Own GAYMBOIII Game

Anyone can build and distribute signed **GAYMBOIII Cartridges** (`.gbcart.tar.gz`) — parents choose which publishers to trust on their handheld's keyring, and load approved cartridges straight from the Parent Portal (Connect RPC).

1. **Start from a template:**
   - **Elm Canvas (`elm-canvas-v1`, 384×240 @ 60 FPS):** copy [`templates/cartridge-elm/`](templates/cartridge-elm/)
   - **Native ARM64 (`native-arm64`, C/Go/Rust/Roc + SDL2):** copy [`templates/cartridge-native/`](templates/cartridge-native/)
2. **Fill out `cartridge.toml` + `96×72` `cover.png`:**
   - Every cartridge **must** declare an **`esrb_rating`** (`"E"`, `"E10+"`, `"T"`, `"M"`, or `"RP"`) plus optional `content_descriptors` (e.g. `["Mild Cartoon Violence"]`), which are shown to parents before loading and on the Library dock.
3. **Test locally:**
   - Run `just sim-game path/to/elm.js` (browser simulator) or `just library-local` (native 640×480 SDL2 window).
4. **Sign & publish for free on GitHub (Pages + Releases):**
   ```bash
   # Generate your own Ed25519 publisher keypair once (never commit the private key!)
   just cartridge-keygen --out ~/.config/gaymboiii/my-studio.ed25519

   # Build, pack, sign, and generate a static catalog + mobile download page
   just build-games --offline
   just pack-cartridges --key ~/.config/gaymboiii/my-studio.ed25519 --publisher-id my-studio
   just build-catalog --base-url https://github.com/<you>/<repo>/releases/download/v1.0.0 \
     --key ~/.config/gaymboiii/my-studio.ed25519 --publisher-id my-studio --publisher-name "My Studio"
   ```
   Upload `.build/cartridges/*.gbcart.tar.gz` to a GitHub Release and publish `.build/catalog/` to GitHub Pages (see [`.github/workflows/publish-catalog.yml`](.github/workflows/publish-catalog.yml) for a full automated example).
5. **Share with parents:** Share your **Catalog URL** and **64-char Ed25519 public key hex**. Parents add your key once under **Trusted Publishers Keyring** in the Parent Portal (`M` → Parent Connect), then tap **Check Catalog → Load** to install your games live onto the handheld.

Full schema, port/runtime contracts, and publishing reference: **[Cartridge Specification (v1)](docs/cartridge-spec.md)**.

---

## Core Principles

- **Nothing is permanent:** The RG35XX Pro has **no internal OS storage**—everything boots from the removable **TF1 microSD card**. Both stock OEM cards stay untouched in safe storage as a 100% factory fallback.
- **100% offline by default:** Wi-Fi (`8821cs.ko`, `S02network.sh`) and Bluetooth (`rtl_btlpm.ko`, `S75bluetooth.sh`, `bluetoothd`) are disabled at OS, init, suspend/wake, and Kiosk levels (`config/device.toml`). Reversible anytime via `MUOS/overlay/revert.sh`.
- **Safety first (never brick the handheld, never touch the wrong Mac disk):**
  - Keep both stock OEM TF1 cards untouched; only write to **spare Kingston 64GB microSD cards**.
  - **Charging safety:** Only charge with a standard **5V / 1.5A–2A USB-A to USB-C** cable/adapter (avoid high-wattage USB-C PD chargers).
  - `gaymboiii-tool sd flash` defaults to `--dry-run`, verifies SHA-256 checksums, hard-refuses APFS/internal/oversized/stock OEM disks, and requires `--confirm=diskN`.
- **Self-contained & explicit:** Pinned tools in `mise.toml`, commands in `justfile`, declarative TOML under `config/`, strongly typed & race-tested Go across `cmd/` and `internal/`.

---

## Target Hardware & Inventory

**Anbernic RG35XX Pro**
- **SoC / RAM:** Allwinner H700 (Quad-core ARM Cortex-A53, `aarch64`), Mali-G31 MP2 GPU, 1 GB LPDDR4 RAM
- **Display:** 3.5" IPS, 640×480 (4:3)
- **Storage:** Dual microSD slots (`TF1` OS, `TF2` optional), no internal eMMC
- **I/O:** Mini-HDMI (720p TV output), Wi-Fi & Bluetooth 4.2 (disabled in V1), USB-C (5V charging; optional muOS ADB gadget mode for dev cards)

| Item | Variant / Model | Qty | Ordered | Status | Subtotal | Notes |
| --- | --- | --- | --- | --- | --- | --- |
| Anbernic RG35XX Pro | Transparent Teal (w/ stock 64GB card in TF1) | 1 | 2026-12-03 | Delivered (2026-12-06) | $74.97 | Gift unit (`KC#2`); stock TF1 card untouched |
| Anbernic RG35XX Pro | Black (w/ stock 64GB card in TF1) | 1 | 2026-12-06 | Delivered (2026-12-11) | $74.97 | Dev unit (`KC#1`, dotted); stock TF1 card untouched |
| Kingston 64GB Canvas Select Plus microSDXC | `SDCS2/64GB` (A1, Class 10, UHS-I) | 2 | 2026-12-06 | Delivered (2026-12-11) | $53.98 | `KC#1` (dev) & `KC#2` (gift) |

*Total: $203.92 before tax ($222.78 with tax). Card reader on macOS: **SanDisk MobileMate Micro** (USB 2.0 via USB-C-to-USB-A adapter).*

---

## Documentation

- [Cartridge Specification (v1)](docs/cartridge-spec.md) & Starter Templates ([`templates/cartridge-elm/`](templates/cartridge-elm/), [`templates/cartridge-native/`](templates/cartridge-native/)) — Authoring, Ed25519 signing, `.gbcart.tar.gz` format, runtime contracts, and third-party catalog publishing
- [Cartridge & Parent Fetch Architecture Plan](docs/plans/cartridges.md) — Signed cartridge store, Connect RPC `ParentService`, and `MUOS/gaymboiii/` layout
- [Implementation Plan](PLAN.md) — Staged rollout (Stages 0–6 complete) & Post-Christmas V2 roadmap
- [RG35XX Pro Device & muOS Environment Facts](docs/device-facts.md) — Live hardware recon (`glibc 2.44`, SDL 2.28.5, `muOS-Keys`, PipeWire, PMIC `axp2202`, radio drivers)
- [Post-Christmas Native Elm/ARM64 Plan](docs/plans/native-elm-games.md) — Measured Cortex-A53 JS benchmarks + V2 paths (`shermes`, Elm→Go/C transpiler, Roc, dual-core render pipelining)
- [Architecture & Planning Decisions](docs/decisions.md) — Locked-in rollout order, Full Level 3 Go strategy, and offline scope
- [Custom OS Options Explorer](docs/custom-os-options.html) — Self-contained interactive HTML comparison of Tier A/B/C custom OS architectures
- [macOS Hardware & MicroSD Card Workflow](docs/sd-card-workflow.md) — Verified USB/reader notes, stock OEM vs. Kingston card checks, and `gaymboiii-tool` safety rules
- [Stock OEM TF1 Card Snapshot](docs/oem-card-snapshot/README.md) — Read-only partition layout & `diskutil -plist` safety test fixtures
