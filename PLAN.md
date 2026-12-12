# Implementation Plan

This document captures the technical design, safety architecture, and phased rollout for building, testing, and flashing Niko's **Anbernic RG35XX Pro** from this repository.

## Goals & Constraints

1. **V1 target (Christmas 2026):** Strict V1 — boot directly into [Mount Diablo](https://github.com/aren55555/diablo-game) with **100% offline operation** (both Wi-Fi and Bluetooth disabled at the OS level for V1; Bluetooth remains toggleable in `config/device.toml` later), smooth 60fps gameplay, chiptune audio, and full built-in + Mini-HDMI/gamepad support.
2. **Ongoing project (post-Christmas):** Evolve seamlessly into a **Game Picker** driven by `config/games.toml` (adding math games like times tables, square roots, basic trig, plus new co-op games) and custom OS features.
3. **Zero bricking / zero data loss:** Never touch either stock TF1 microSD card; only flash the spare Kingston 64GB cards. Enforce strict, unit-tested disk-safety guards on macOS before any write.
4. **Reproducible & self-contained:** `mise` manages all tool versions, `just` wraps every command, Go powers all CLI tooling and the native runtime, and TOML files under `config/` declare hardware, OS image, and games.

---

## Technical Architecture

### 1. Base OS + Thin Overlay (`FROM muos`)
Rather than building a Linux kernel and H700 display/audio/input drivers from scratch, we treat the official **muOS for RG35XX Pro** `.img` as a pinned base image (URL + SHA-256 in `config/device.toml`).

Our thin overlay on top of muOS does only three things:
- **Offline enforcement (defense-in-depth):** Disables Wi-Fi and Bluetooth kernel modules / network services at the OS level (`wifi_enabled = false`, `bluetooth_enabled = false` in `config/device.toml`), combined with muOS Kiosk restrictions so no network/settings UI is exposed. Bluetooth can be re-enabled independently in config later for wireless TV co-op controllers.
- **Direct launch hook:** Uses muOS's `MUOS/init/` (`user_init`) / `mux_launch.sh` application runner hook to launch our runtime binary from the card's user/exFAT partition (so updating the runtime or games never requires re-flashing the OS partitions).
- **Optional branding:** Custom boot splash logo.

### 2. Native Go Runtime & Shared Game Contract
Heavy web browsers (Chromium / Electron / WebKit) are impractical on the Allwinner H700's 1GB RAM and lightweight Linux stack. Instead, we leverage Mount Diablo's existing clean platform boundary (`src/Ports.elm` + `platform/main.ts`):

- **Output from game:**
  - `sprites`: ASCII pixel-art sprite definitions + hex color palette (baked once at startup)
  - `frame`: 6 draw primitives (`rect`, `sprite`, `text`, `circle`, `line`, `alpha`) on a 384×240 logical canvas + `sfx` event list + `muted` flag
  - `music`: chiptune track name (`title`, `climb`, `boss`, `win`, `none`)
- **Input to game:**
  - `gamepads`: 4-player button state (`left`, `right`, `up`, `down`, `start`; extendable with `a`, `b`, `x`, `y`, `select` for future games)

**Runtime design (`cmd/runtime`):**
- Runs compiled Elm JS (or future JS games speaking the same contract) inside an embedded JS engine.
- **Spike-first cross-compilation decision:** Before locking in the runtime backend, we will (1) inspect the real RG35XX Pro's `libSDL2.so` and glibc under muOS (Phase 1), and (2) benchmark pure-Go `goja` on Mount Diablo's compiled Elm output (Phase 2). If `goja` has comfortable 60fps headroom on Cortex-A53, we strongly prefer **zero-CGo Go** (`goja` + `purego` dynamic `dlopen` of `libSDL2`) for effortless `GOOS=linux GOARCH=arm64` cross-compilation on macOS; otherwise we use **CGo** (`QuickJS` + SDL2) via a reproducible Linux ARM64 cross-toolchain (Docker/Zig).
- Renders via **SDL2** (hardware-scaled 384×240 → 640×480 with nearest-neighbor pixel sharpness, identical on macOS and RG35XX Pro).
- Synthesizes Mount Diablo's 8-bit chiptune music and SFX in Go PCM audio (`square`, `triangle`, `sawtooth`, `sine`, 8-bit noise, simple filters) streamed to SDL2 Audio—100% deterministic and unit-testable.
- Maps SDL2 GameController/keyboard events (with a safe quit/menu chord for future Game Picker navigation).
- Future games can either target this same web+handheld contract (working on both GitHub Pages and the RG35XX Pro) **or** ship as standalone `linux/arm64` binaries launched by the Game Picker.

### 3. Configuration Schema (`config/`)

#### `config/device.toml`
Declares target hardware, pinned base OS image, offline policy, and disk-safety limits:
```toml
[device]
name = "rg35xx-pro"
arch = "linux/arm64"
screen_width = 640
screen_height = 480

[os]
name = "muos"
# Pinned during Phase 2 after verifying the latest official RG35XX Pro release
image_url = ""
image_sha256 = ""

[network]
wifi_enabled = false
bluetooth_enabled = false

[safety]
# Hard limits enforced by rgtool before any disk write
max_disk_size_gb = 128
require_removable = true
require_external = true
```

#### `config/games.toml`
Declarative list of Git repositories that make up the game library:
```toml
[[games]]
id = "mount-diablo"
title = "Mount Diablo"
repo = "https://github.com/aren55555/diablo-game.git"
ref = "main"
runtime = "elm-canvas-v1"
entrypoint = "elm.js"
enabled = true
```

### 4. Planned Repository Layout

```text
rg35xx-pro/
├── README.md
├── PLAN.md
├── mise.toml                 # Pinned deps: go, just, elm (npm:@lydell/elm), bun
├── justfile                  # All operations (check, test, sd-detect, build-games, run-local, deploy, flash)
├── go.mod
├── go.sum
├── config/
│   ├── device.toml           # Hardware target, base OS pin, offline policy, disk safety caps
│   └── games.toml            # List of game Git repos
├── cmd/
│   ├── rgtool/               # Typed, unit-tested Go CLI (config, SD detect/flash, repo sync/build, deploy)
│   └── runtime/              # Native Go runtime + future Game Picker (macOS 640×480 & linux/arm64)
├── internal/
│   ├── config/               # Strict TOML parsing + validation + tests
│   ├── disk/                 # macOS diskutil plist parser + safety guard rules + tests
│   ├── builder/              # Git repo fetch/pin + game build pipeline + manifest generation
│   ├── runtime/              # Embedded JS host, 6-primitive pixel renderer, 5×7 font, chiptune synth, input
│   └── overlay/              # Offline Wi-Fi disable + direct-launch hook + splash generator
└── docs/
    ├── decisions.md          # Architecture, runtime spike, and V1 scope decisions
    ├── sd-card-workflow.md   # macOS reader findings, OEM vs. Kingston cards, safety rules
    ├── device-facts.md       # Real RG35XX Pro + muOS environment facts (captured in Phase 1)
    ├── oem-card-snapshot/    # Read-only metadata & diskutil plist fixtures of stock TF1 card
    └── receipts/             # Purchase receipts
```

### 5. Safety Guardrails (Enforced in Code + Tests)

Every disk operation in `internal/disk` is unit-tested against mocked `diskutil` plist fixtures:
1. **Default dry-run:** `just flash` runs `--dry-run` unless explicitly invoked with `--confirm=<diskID>` (e.g., `disk4`).
2. **Mandatory disk eligibility checks (hard fail if any fail):**
   - Must be **external** (`Internal == false`)
   - Must be **physical whole disk** (`WholeDisk == true` and `VirtualOrPhysical == "Physical"`, rejecting synthesized APFS containers and `.dmg`/Simulator disk images)
   - Must be **removable / ejectable** (`RemovableMediaOrExternalDevice == true` and `Ejectable == true`)
   - Must NOT contain any `APFS` or macOS system volume (`/`, `/System/Volumes/*`)
   - Must be `<= safety.max_disk_size_gb` (e.g., 128GB max for our 64GB Kingston cards—automatically blocks external backup SSDs)
   - Must NOT match the **stock Anbernic OEM TF1 card signature** (multi-partition layout with `Volumn` volume or stock `A0085546-4166-744A-A353-FCA9272B8E4*` partition UUIDs—see [`docs/oem-card-snapshot/`](docs/oem-card-snapshot/README.md))
3. **Image integrity:** Verify SHA-256 of the downloaded base OS `.img` before flashing; verify written files on deploy.
4. **Save preservation:** `just deploy` syncs `/games/<id>/` and `/runtime/` while never deleting `/saves/`.

---

## Phased Rollout

With both RG35XX Pro units and the 2× Kingston 64GB spare cards in hand (delivered **Dec 11, 2026**), we execute **device reconnaissance right after Phase 0** so the native runtime is built against exact on-device library, input, and muOS facts.

### Phase 0 — Repo Scaffold & Safe SD Tooling
- [x] Add `mise.toml` (`go`, `golangci-lint`, `just`) and starter `justfile` (`setup`, `doctor`, `clean`).
- [ ] Add `.gitignore`, `go.mod`, `config/device.toml`, and `config/games.toml` (with Mount Diablo).
- [ ] Implement `internal/config` (strict TOML parser + validation) and `internal/disk` (macOS `diskutil list -plist` + `diskutil info -plist` parser + safety eligibility classifier).
- [ ] Implement `cmd/rgtool` subcommands: `config validate`, `sd detect` (100% read-only), and `sd flash` (download + SHA-256 verify + `.img.gz` stream + `--dry-run` default + explicit `--confirm=diskN`).
- [ ] Add Go unit tests covering valid/invalid TOML configs and disk refusal cases (internal SSD, APFS container, Simulator disk images, oversized external drive, stock Anbernic OEM card using `docs/oem-card-snapshot/` fixtures, and valid 64GB Kingston SD card).
- [ ] Wire `just check`, `just test`, `just sd-detect`, and `just flash` and verify on this Mac.

### Phase 1 — Spare-Card muOS Boot & Real Device Recon (Kingston Card #1)
- [ ] Label and store both stock TF1 microSD cards safely (never modify them).
- [ ] Insert **Kingston Card #1** into the Mac's microSD card reader and verify `just sd-detect` uniquely identifies it while rejecting internal disks and Simulator disk images.
- [ ] Pin the official **muOS for RG35XX Pro** (`.img.gz`) release URL + SHA-256 in `config/device.toml`.
- [ ] Flash Kingston Card #1 via `just flash` (`--dry-run` first, then `--confirm=diskN`).
- [ ] Boot the **Black** dev RG35XX Pro from Kingston Card #1; confirm hardware boots cleanly and swapping the stock card back restores stock OS untouched.
- [ ] Record exact device environment facts in `docs/device-facts.md` (Linux kernel, glibc version, `libSDL2.so` path/version, SDL env vars from `mux_launch.sh`, gamepad button/axis mappings, Wi-Fi & Bluetooth kernel modules/services, `MUOS/init/` hook behavior, exFAT partition mount path).

### Phase 2 — Runtime Spike & Native Mount Diablo Build (macOS + ARM64)
- [ ] Add `elm` (`npm:@lydell/elm`) and `bun` (if needed) to `mise.toml` and implement `internal/builder` (`just build-games`) to clone/update repos from `config/games.toml`, compile Mount Diablo's Elm source (`elm make --optimize`), and emit a self-contained bundle under `.build/games/mount-diablo/`.
- [ ] **Runtime spike:** Benchmark pure-Go `goja` executing Mount Diablo's compiled Elm output (`Ports.elm` shim for `window`/`requestAnimationFrame`/events) and evaluate against Phase 1's device facts to lock in **zero-CGo (`goja` + `purego` SDL2)** vs. **CGo (`QuickJS` + SDL2)**.
- [ ] Implement `internal/runtime` + `cmd/runtime`:
  - Sprite baker + 384×240 framebuffer renderer (`r`, `s`, `t`, `c`, `l`, `a`) + 5×7 bitmap font
  - Chiptune audio synthesizer + step sequencer (matching `platform/audio.ts`)
  - SDL2 video/audio/input host (`just run-local` launches Mount Diablo in a 640×480 macOS window)
- [ ] Add headless automated tests (stepping frames, asserting non-blank render output, exercising synth PCM generation, testing gamepad input state transitions).
- [ ] Verify `linux/arm64` cross-compilation (`just build-runtime-arm64`) targeting the exact muOS environment documented in Phase 1.

### Phase 3 — Run Mount Diablo on RG35XX Pro (Strict V1, 100% Offline)
- [ ] Implement `just deploy` to sync the `linux/arm64` runtime + built game bundles onto the card's user/exFAT partition (preserving `/saves/`).
- [ ] Run Mount Diablo on the Black dev RG35XX Pro; verify locked 60fps, chiptune audio, D-pad/buttons, volume/power controls, and Mini-HDMI TV output.
- [ ] Implement `internal/overlay`:
  - Disable both Wi-Fi and Bluetooth at the OS level + apply muOS Kiosk restrictions (verify wireless interfaces/radios remain absent/down after reboot).
  - Configure direct boot into Mount Diablo on power-on via `MUOS/init/` + `mux_launch.sh` wrapper.
- [ ] End-to-end reproducibility test: flash **Kingston Card #2** from scratch via `just flash` + `just deploy` and verify it boots straight into Mount Diablo on Niko's gift unit.

### Phase 4 — Gift Polish & Ongoing Evolution (Post-V1)
- [ ] Custom boot splash screen (Mount Diablo / Niko branding).
- [ ] **Game Picker:** Replace single-game launch with a lightweight picker reading `config/games.toml` (with artwork, title, description, and a clean chord to return to the picker).
- [ ] **New Games:** Add educational & arcade repos to `config/games.toml` (times tables, square roots, basic trig, new co-op games).
- [ ] **OS Features:** Optional Bluetooth enable for wireless Mini-HDMI co-op controllers, battery/volume/brightness HUD, play-time/high-score stats, custom themes, and optional TF2 "game cartridge" swap workflow.
