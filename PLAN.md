# Implementation Plan

This document captures the technical design, safety architecture, and phased rollout for building, testing, and flashing Niko's **Anbernic RG35XX Pro** from this repository.

## Goals & Constraints

1. **V1 target (Christmas 2026):** Boot cleanly into [Mount Diablo](https://github.com/aren55555/diablo-game) with **100% offline operation** (Wi-Fi disabled at the OS level), smooth 60fps gameplay, chiptune audio, and full built-in + Mini-HDMI/gamepad support.
2. **Ongoing project (post-Christmas):** Evolve seamlessly into a **Game Picker** driven by `config/games.toml` (adding math games like times tables, square roots, basic trig, plus new co-op games) and custom OS features.
3. **Zero bricking / zero data loss:** Never touch either stock TF1 microSD card; only flash the spare Kingston 64GB cards. Enforce strict, unit-tested disk-safety guards on macOS before any write.
4. **Reproducible & self-contained:** `mise` manages all tool versions, `just` wraps every command, Go powers all CLI tooling and the native runtime, and TOML files under `config/` declare hardware, OS image, and games.

---

## Technical Architecture

### 1. Base OS + Thin Overlay (`FROM muos`)
Rather than building a Linux kernel and H700 display/audio/input drivers from scratch, we treat the official **muOS for RG35XX Pro** `.img` as a pinned base image (URL + SHA-256 in `config/device.toml`).

Our thin overlay on top of muOS does only three things:
- **Offline enforcement:** Blacklists/disables the Wi-Fi kernel module and disables network startup services so Wi-Fi cannot initialize (while keeping Bluetooth configurable independently in `config/device.toml` for future wireless TV co-op controllers).
- **Direct launch hook:** Hooks muOS boot to launch our runtime binary from the card's user/exFAT partition (so updating the runtime or games never requires re-flashing the OS partitions).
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
- Runs compiled Elm JS (or future JS games speaking the same contract) inside an embedded JS engine (Phase 1 spike benchmarks pure-Go `goja` vs. CGo/QuickJS to confirm locked 60fps budget).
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
    └── receipts/             # Purchase receipts
```

### 5. Safety Guardrails (Enforced in Code + Tests)

Every disk operation in `internal/disk` is unit-tested against mocked `diskutil` plist fixtures:
1. **Default dry-run:** `just flash` runs `--dry-run` unless explicitly invoked with `--confirm=<diskID>` (e.g., `disk4`).
2. **Mandatory disk eligibility checks (hard fail if any fail):**
   - Must be **external** (`Internal == false`)
   - Must be **physical whole disk** (`WholeDisk == true`, not synthesized APFS container)
   - Must be **removable / ejectable** (`RemovableMediaOrExternalDevice == true`)
   - Must NOT contain any `APFS` or macOS system volume (`/`, `/System/Volumes/*`)
   - Must be `<= safety.max_disk_size_gb` (e.g., 128GB max for our 64GB Kingston cards—automatically blocks external backup SSDs)
3. **Image integrity:** Verify SHA-256 of the downloaded base OS `.img` before flashing; verify written files on deploy.
4. **Save preservation:** `just deploy` syncs `/games/<id>/` and `/runtime/` while never deleting `/saves/`.

---

## Phased Rollout

Ordered so we can complete **Phase 0 and Phase 1 entirely on macOS** before the spare Kingston 64GB cards and second (Black) RG35XX Pro arrive on **Friday, Dec 11, 2026**.

### Phase 0 — Repo Scaffold & Read-Only SD Detector (Zero Disk Writes)
*Can start immediately.*
- [ ] Add `mise.toml` (pinning `go`, `just`, `npm:@lydell/elm`, `bun`), `.gitignore`, `go.mod`, `justfile`.
- [ ] Add `config/device.toml` and `config/games.toml` with Mount Diablo.
- [ ] Implement `internal/config` (strict TOML parser + validation) and `internal/disk` (macOS `diskutil list -plist` + `diskutil info -plist` parser + safety eligibility classifier).
- [ ] Implement `cmd/rgtool` subcommands: `config validate` and `sd detect` (100% read-only).
- [ ] Add Go unit tests covering valid/invalid TOML configs and disk refusal cases (internal SSD, APFS container, oversized external drive, valid 64GB SD card).
- [ ] Verify `just check`, `just test`, and `just sd-detect` on this Mac.

### Phase 1 — Build & Run Mount Diablo Natively on macOS
*Can start immediately (before spare SD cards arrive).*
- [ ] Implement `internal/builder` (`just build-games`) to clone/update repos from `config/games.toml`, compile Mount Diablo's Elm source (`elm make --optimize`), and emit a self-contained bundle under `.build/games/mount-diablo/`.
- [ ] Spike embedded JS execution of Mount Diablo's compiled Elm output (`Ports.elm` shim for `window`/`requestAnimationFrame`/events) and benchmark frame time (`goja` vs. QuickJS) to ensure comfortable 60fps headroom for an ARM Cortex-A53.
- [ ] Implement `internal/runtime` + `cmd/runtime`:
  - Sprite baker + 384×240 framebuffer renderer (`r`, `s`, `t`, `c`, `l`, `a`) + 5×7 bitmap font
  - Chiptune audio synthesizer + step sequencer (matching `platform/audio.ts`)
  - SDL2 video/audio/input host (`just run-local` launches Mount Diablo in a 640×480 macOS window)
- [ ] Add headless automated tests (stepping frames, asserting non-blank render output, exercising synth PCM generation, testing gamepad input state transitions).
- [ ] Verify `linux/arm64` cross-compilation (`just build-runtime-arm64`) produces a clean ARM64 binary on macOS.

### Phase 2 — Safe Spare-Card Base OS Boot Test (Arriving Dec 11)
*Starts when the 2× Kingston 64GB cards + Black dev unit arrive.*
- [ ] Label and store both stock TF1 microSD cards safely (never modify them).
- [ ] Insert Kingston Card #1 into the USB-C card reader and verify `just sd-detect` uniquely detects it while rejecting internal disks.
- [ ] Pin the official **muOS for RG35XX Pro** release URL + SHA-256 in `config/device.toml`.
- [ ] Implement `rgtool flash` (download + SHA-256 verify + `--dry-run` preview + explicit `--confirm=diskN` write) and flash Kingston Card #1.
- [ ] Boot the **Black** dev RG35XX Pro from Kingston Card #1; confirm hardware works and swapping the stock card back restores stock OS cleanly.
- [ ] Document exact device environment facts (Linux kernel, glibc version, `libSDL2.so` path, gamepad button mappings, Wi-Fi kernel module, muOS boot hook location).

### Phase 3 — Run Mount Diablo on RG35XX Pro (100% Offline)
- [ ] Implement `just deploy` to sync the `linux/arm64` runtime + built game bundles onto the card's exFAT data partition (preserving `/saves/`).
- [ ] Run Mount Diablo on the Black dev RG35XX Pro; verify locked 60fps, sound, D-pad/buttons, volume/power controls, and Mini-HDMI TV output.
- [ ] Implement `internal/overlay`:
  - Disable Wi-Fi at the OS level (verify Wi-Fi interface is absent / radio down after reboot).
  - Configure direct boot into Mount Diablo on power-on.
- [ ] End-to-end reproducibility test: flash **Kingston Card #2** from scratch via `just flash` + `just deploy` and verify it boots straight into Mount Diablo on Niko's gift unit.

### Phase 4 — Gift Polish & Ongoing Evolution
- [ ] Custom boot splash screen (Mount Diablo / Niko branding).
- [ ] **Game Picker:** Replace single-game launch with a lightweight picker reading `config/games.toml` (with artwork, title, description, and a clean chord to return to the picker).
- [ ] **New Games:** Add educational & arcade repos to `config/games.toml` (times tables, square roots, basic trig, new co-op games).
- [ ] **OS Features:** Battery/volume/brightness HUD, play-time/high-score stats, custom themes, and optional TF2 "game cartridge" swap workflow.
