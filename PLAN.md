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
├── mise.toml                 # Pinned deps: go, golangci-lint, just, colima, lima, docker-cli (+ elm later)
├── justfile                  # All operations (doctor, vm-up/down, sim-linux, check, test, sd-detect, build-games, run-local, deploy, flash)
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

## Staged Validation Rollout (Dec 11 &rarr; Dec 25, 2026)

Strategy: **Path 1 + Full Level 3 in Go** (see [`docs/decisions.md`](docs/decisions.md) and [`docs/custom-os-options.html`](docs/custom-os-options.html)). We use official muOS strictly as the invisible H700 Linux/driver base (Layers 1–3) and own 100% of the fullscreen user experience in Go (Level 3), while keeping both stock OEM TF1 cards untouched for a 100% zero-brick fallback.

Every stage below has a concrete **Validation Gate** that must pass before moving on.

### Stage 0 — Repo Scaffold & Safe SD Tooling *(Target: Dec 12)*
- [x] Add `mise.toml` (`go`, `golangci-lint`, `just`, `colima`, `lima`, `docker-cli`) and `justfile` (`setup`, `doctor`, `vm-up`, `vm-status`, `vm-down`, `sim-smoke`, `clean`).
- [x] Add `.gitignore`, `go.mod`, `config/device.toml`, and `config/games.toml` (with Mount Diablo).
- [x] Implement `internal/config` (strict TOML parser + validation) and `internal/disk` (macOS `diskutil list -plist` + `diskutil info -plist` parser + safety eligibility classifier).
- [x] Implement `cmd/rgtool` subcommands: `config validate`, `sd detect` (100% read-only), and `sd flash` (download + SHA-256 verify + `.img.gz` stream + `--dry-run` default + explicit `--confirm=diskN`).
- [x] Add Go unit tests covering valid/invalid TOML configs and disk refusal cases (internal SSD, APFS container, Simulator disk images, oversized external drive, stock Anbernic OEM card using `docs/oem-card-snapshot/` fixtures, and valid 64GB Kingston SD card).
- [x] Wire `just check`, `just test`, `just sd-detect`, and `just flash`.
- **Validation Gate:** `just check && just test` pass; inserting **Kingston Card #1** into the MobileMate Micro shows *only* that card as eligible in `just sd-detect` (and rejects internal disks, Simulator images, and OEM layouts).

### Stage 1 — Stock-Safe muOS Boot & Device Recon *(Target: Dec 12–13)*
- [ ] Confirm both stock OEM TF1 microSD cards are labeled and stored safely (never modified).
- [ ] Pin the official **muOS for RG35XX Pro** (`RG35XXPRO` `.img.gz`) release URL + SHA-256 in `config/device.toml`.
- [ ] Flash **Kingston Card #1** via `just flash` (`--dry-run` first, then `--confirm=diskN`).
- [ ] Boot the **Black** dev RG35XX Pro from Kingston Card #1; verify swapping the stock OEM card back boots stock OS cleanly.
- [ ] Capture exact hardware/OS facts in `docs/device-facts.md` (Linux kernel, glibc version, `libSDL2.so` path/version, SDL env vars from `mux_launch.sh`, gamepad `evdev` button/stick mappings, Wi-Fi & Bluetooth kernel modules/services, `MUOS/init/` hook behavior, exFAT partition mount path).
- **Validation Gate:** Black dev unit boots muOS cleanly from Kingston Card #1, stock card fallback is verified, and `docs/device-facts.md` is complete.

### Stage 2 — Level 3 "Hello Pixels" Smoke Test on Hardware *(Target: Dec 13–14)*
*De-risks cross-compilation, `libSDL2.so` loading (`purego` vs. CGo), audio, and controls early—before building the full game runtime.*
- [ ] Build a minimal `cmd/runtime` Go binary (`linux/arm64`) that renders a 640×480 nearest-neighbor test pattern, plays a simple synthesized tone, displays live D-pad/button/stick presses, and exits cleanly on a hotkey chord.
- [ ] Add `just sim-linux` (and optional `just sim-ui` 640×480 noVNC view) running the exact `linux/arm64` binary & `mux_launch.sh` inside a 1 GB RAM-capped Colima (`vz`) container matching Stage 1's glibc/`libSDL2.so` versions.
- [ ] Implement `just build-runtime-arm64` and `just deploy` (syncing to the exFAT partition while preserving `/saves/`).
- [ ] Launch via a minimal `mux_launch.sh` wrapper on the **Black** dev unit.
- **Validation Gate:** `just sim-linux` passes headless Linux `arm64` verification in Colima, and our Go binary runs fullscreen at 60fps on the RG35XX Pro with crisp pixels, audible sound, and verified controller input.

### Stage 3 — Mount Diablo Native Runtime on macOS *(Target: Dec 15–18)*
- [ ] Add `elm` (`npm:@lydell/elm`) and `bun` (if needed) to `mise.toml` and implement `internal/builder` (`just build-games`) to clone/update repos from `config/games.toml`, compile Mount Diablo's Elm source (`elm make --optimize`), and emit `.build/games/mount-diablo/`.
- [ ] **JS engine spike:** Benchmark pure-Go `goja` executing Mount Diablo's compiled Elm output (`Ports.elm` shim for `window`/`requestAnimationFrame`/events) against the 16.6ms Cortex-A53 budget; fall back to CGo/QuickJS only if headroom is tight.
- [ ] Implement full `internal/runtime`:
  - Sprite baker + 384×240 framebuffer renderer (`r`, `s`, `t`, `c`, `l`, `a`) + 5×7 bitmap font
  - Chiptune audio synthesizer + step sequencer (matching `platform/audio.ts`)
  - SDL2 video/audio/input host (`just run-local` launches Mount Diablo in a 640×480 macOS window)
- [ ] Add headless automated tests (stepping frames, asserting non-blank render output, exercising synth PCM generation, testing gamepad input state transitions).
- **Validation Gate:** `just run-local` plays Mount Diablo smoothly on macOS at 60fps with full chiptune audio/SFX and controls, and headless Go tests pass.

### Stage 4 — Mount Diablo Live on Black Dev Unit *(Target: Dec 19–20)*
- [ ] Cross-compile `linux/arm64` runtime (`just build-runtime-arm64`) and `just deploy` Mount Diablo onto **Kingston Card #1**.
- [ ] Play-test on the **Black** RG35XX Pro (handheld mode + Mini-HDMI TV output).
- **Validation Gate:** Full playthrough works on hardware at locked 60fps with crisp pixel scaling, chiptune music/SFX, responsive D-pad/buttons, working volume/power/sleep controls, and verified Mini-HDMI output.

### Stage 5 — 100% Offline Lockdown, Direct Boot & Branding *(Target: Dec 21–22)*
- [ ] Implement `internal/overlay`:
  - Disable both **Wi-Fi and Bluetooth** at the OS level (`wifi_enabled = false`, `bluetooth_enabled = false`) + apply muOS Kiosk restrictions.
  - Configure direct boot into Mount Diablo on power-on via `MUOS/init/` + `mux_launch.sh` (zero muOS menus exposed).
  - Add custom 24-bit `bootlogo.bmp` splash (Level 1 branding) so power-on feels 100% bespoke.
- **Validation Gate:** Cold-booting the Black unit goes straight from custom boot splash into Mount Diablo; Wi-Fi & Bluetooth interfaces/radios are confirmed absent/down after reboot; no settings/network UI is reachable.

### Stage 6 — Clean Gift-Card Repro & Soak Test *(Target: Dec 23–24)*
- [ ] Flash **Kingston Card #2** completely from scratch via `just flash` + `just deploy` + overlay.
- [ ] Insert Kingston Card #2 into Niko's **Transparent Teal** gift unit and run a final checklist: cold boot, gameplay soak test, audio/volume, sleep/shutdown, 5V/1.5A–2A charging check, and Mini-HDMI check.
- **Validation Gate:** Gift unit boots reliably straight into Mount Diablo from a freshly reproducible card; both stock OEM cards remain safely stored; ready for Christmas morning.

### Post-Christmas Evolution (2027+)
- [ ] **Custom Go Game Picker (Level 3):** Replace single-game launch with a full custom Go OS UI reading `config/games.toml` (artwork, descriptions, battery/volume/brightness HUD, play-time/high-score stats, safe return-to-picker chord).
- [ ] **New Games:** Add educational & arcade repos to `config/games.toml` (times tables, square roots, basic trig, new co-op games) plus optional Bluetooth enable for wireless Mini-HDMI co-op controllers.
- [ ] **Optional Tier B Custom Appliance OS:** Replace muOS's Layer 3 rootfs with a tiny (~40 MB) Buildroot/Go-as-init SD image reusing the proven H700 kernel + `.dtb` (dropping our existing Go Game Picker & runtime straight in with zero rewrite).
