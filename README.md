# rg35xx-pro

An ongoing, self-contained project to build, test, and deploy custom games and an evolving offline handheld OS experience for Niko's **Anbernic RG35XX Pro**—starting with [Mount Diablo](https://github.com/aren55555/diablo-game) and growing into a custom game picker, future games (e.g., times tables, square roots, basic trig, arcade co-op), and custom OS features.

## Core Principles

- **Nothing is permanent:** The RG35XX Pro has **no internal OS storage**—everything boots from the removable **TF1 microSD card**. Keeping the stock microSD untouched guarantees a 100% factory fallback at any time. Everything we build is declarative and reproducible from this repo.
- **100% offline always:** Wi-Fi is disabled at the OS level (driver/network services disabled, no network/settings UI exposed). Bluetooth can be toggled independently in config if we later want wireless controllers for 4-player TV co-op over Mini-HDMI.
- **Safety first (never brick the handheld, never touch the wrong Mac disk):**
  - Keep the stock microSD card untouched in a safe place; only ever write to a **separate name-brand spare microSD card**.
  - **Hardware charging note:** Only charge the RG35XX Pro with a standard **5V / 1.5A–2A USB-A to USB-C** cable/adapter (avoid high-wattage USB-C PD laptop chargers).
  - All disk operations default to `--dry-run`, verify SHA-256 checksums, hard-refuse internal/APFS/non-removable/oversized disks, and require explicit disk-ID confirmation.
- **Self-contained & explicit:**
  - `mise` manages all toolchain dependencies (`mise.toml`).
  - `just` provides the entry point for every command (`justfile`).
  - **Go** is preferred for custom scripts and tooling, with strong typing and unit tests.
  - Device settings and the game library live in declarative TOML files under `config/`.

## Target Hardware

**Anbernic RG35XX Pro**
- **SoC / RAM:** Allwinner H700 (Quad-core ARM Cortex-A53, 64-bit `aarch64`), Mali-G31 MP2 GPU, 1GB LPDDR4 RAM
- **Display:** 3.5" IPS, 640×480 (4:3)
- **Storage:** Dual microSD slots (`TF1` for OS, `TF2` optional for games/cartridge swaps), no internal eMMC
- **I/O:** Mini-HDMI (TV output), Bluetooth 4.2, Wi-Fi (disabled in our build), USB-C (power/charging only on stock firmware—macOS connects via microSD card reader, not direct USB)

## Hardware Inventory

| Item | Variant / Model | Qty | Ordered | Status | Subtotal | Receipt | Notes |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Anbernic RG35XX Pro | Transparent Teal (w/ stock 64GB card in TF1) | 1 | 2026-12-03 | Delivered (2026-12-06) | $74.97 | [Receipt](docs/receipts/2026-12-03-rg35xx-pro-teal.pdf) | Keep stock TF1 card untouched |
| Anbernic RG35XX Pro | Black (w/ stock 64GB card in TF1) | 1 | 2026-12-06 | Delivered (2026-12-11) | $74.97 | [Receipt](docs/receipts/2026-12-06-rg35xx-pro-black.pdf) | Second unit (dev / gift pair); keep stock TF1 card untouched |
| Kingston 64GB Canvas Select Plus microSDXC | `SDCS2/64GB` (A1, Class 10, UHS-I, 100MB/s, w/ SD adapter) | 2 | 2026-12-06 | Delivered (2026-12-11) | $53.98 | [Receipt](docs/receipts/2026-12-06-kingston-64gb-microsd-x2.pdf) | Spare OS/game cards (1 per unit) |

*Total: $203.92 before tax ($222.78 with tax).*

*Card reader on macOS:* **SanDisk MobileMate Micro** (USB 2.0 via USB-C-to-USB-A adapter) — verified working with 64GB microSDXC cards.

## Documentation

- [Implementation Plan](PLAN.md) — Staged validation rollout (Dec 11 → Dec 25), architecture, config schemas, and safety guardrails
- [Architecture & Planning Decisions](docs/decisions.md) — Locked-in rollout order, Full Level 3 Go strategy, strict V1 offline scope, and runtime spike plan
- [Custom OS Options Explorer](docs/custom-os-options.html) — Self-contained interactive HTML comparison of Tier A/B/C custom OS architectures and roadmaps
- [macOS Hardware & MicroSD Card Workflow](docs/sd-card-workflow.md) — Verified USB/reader notes, distinguishing stock OEM vs. Kingston cards, and `rgtool` safety rules
- [Stock OEM TF1 Card Snapshot](docs/oem-card-snapshot/README.md) — Read-only partition layout, `diskutil -plist` fixtures, and local raw backup procedure
