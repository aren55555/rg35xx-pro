# Architecture Plan: Self-Contained Signed Cartridges & Parent Remote Fetch

**Status:** Design Approved (Pre-Implementation)  
**Target:** `rg-runtime`, `gaymboiii-tool`, `internal/cartridge`, `internal/parentconn`, `proto/gaymboiii/v1/`

---

## 1. Goals & Core Principles

1. **Game-agnostic runtime:** `rg-runtime` must contain zero game-specific code (no hardcoded cover art, titles, or sort exceptions). Installing a brand-new game never requires rebuilding `rg-runtime`.
2. **Single portable artifact (`.gbcart.tar.gz`):** Local builds, SD card deploys, ADB deploys, Phone-as-Courier uploads, and future Home-Wi-Fi OTA pulls all consume the exact same signed cartridge archive.
3. **Cryptographic trust via Publisher Keyring:** Cartridges are verified with **Ed25519** against a keyring of trusted publishers (built-in official key + optional parent-added publisher keys). All trusted publishers have equal runtime permissions (`elm-canvas-v1` and `native-arm64`).
4. **Offline-first delivery:** Ship **Phone-as-Courier** first (parent downloads `.gbcart.tar.gz` from a static GitHub Releases/Pages catalog on their phone, joins the handheld's `GAYMBOIII-*` SoftAP, and uploads via Parent Portal). The handheld stays 100% air-gapped from WAN, while the exact same `CartridgeStore` + signed catalog later powers `NETWORK_MODE_PARENT_OTA`.
5. **Clean SD card separation & save safety:** Dedicated `/mnt/mmc/MUOS/gaymboiii/` directory tree separating installed immutable cartridges from persistent save data and config, with atomic staged upgrades and rollback safety.

---

## 2. On-Device Storage Layout (`/mnt/mmc/MUOS/gaymboiii/`)

Clean break from storing games inside `/mnt/mmc/MUOS/application/Mount Diablo/`:

```text
/mnt/mmc/MUOS/gaymboiii/
├── cartridges/
│   ├── mount-diablo/          # Extracted, verified cartridge directory (immutable while installed)
│   │   ├── cartridge.pb       # Canonical Protobuf manifest
│   │   ├── cartridge.sig      # Raw 64-byte Ed25519 signature over domain-separated cartridge.pb
│   │   ├── cover.png          # 96x72 cartridge cover art
│   │   ├── elm.js             # Entrypoint (or ARM64 ELF binary for native-arm64)
│   │   └── assets/...         # Optional bundled sprites, audio, fonts, levels
│   ├── times-table/
│   ├── flag-quiz/
│   └── wave-lab/
├── saves/
│   └── <cartridge-id>/        # Persistent per-game save data (never touched on upgrade; preserved by default on uninstall)
├── config/
│   ├── settings.pb            # Canonical DeviceSettings protobuf (migrated from MUOS/config/gaymboiii-settings.pb)
│   └── theme.txt              # Active colorway (migrated from MUOS/config/gaymboiii-theme.txt)
└── staging/                   # Temporary extraction & verification dir (cleaned on startup)
```

### Backwards-Compatible Migration (Zero-Breakage Upgrade)
- On first boot of the updated `rg-runtime`:
  - If `MUOS/gaymboiii/config/settings.pb` does not exist yet and legacy `/mnt/mmc/MUOS/config/gaymboiii-settings.pb` exists, copy it over seamlessly. Same for `gaymboiii-theme.txt`.
  - `mux_launch.sh` passes `--data-dir=/mnt/mmc/MUOS/gaymboiii` (with a local dev default of `.build/gaymboiii` on macOS/Linux desktops).
  - If `cartridges/` is empty and legacy `$APP_DIR/games/` exists, `discover` can either fall back read-only or log a clear deploy hint; `just deploy` / `just deploy-adb` will populate `MUOS/gaymboiii/cartridges/` directly via `.gbcart.tar.gz`.

---

## 3. Cartridge Package Format (`.gbcart.tar.gz`)

Every distributable game is a gzip-compressed tar archive named `<id>-<version>.gbcart.tar.gz`.

### Archive Contents
```text
cartridge.pb          # Deterministic Protobuf manifest (contains SHA-256 + size of every payload file)
cartridge.sig         # 64-byte raw Ed25519 signature
cover.png             # 96x72 PNG cover art (required; listed in cartridge.pb files)
<entrypoint>          # e.g. elm.js or bin/game-arm64 (required; listed in cartridge.pb files)
<optional assets...>  # Any relative files (sprites/, audio/, fonts/, data/, etc.; all listed in cartridge.pb files)
```

### Cryptographic Verification Model
Signing `cartridge.pb` directly (instead of signing the outer `.tar.gz` bytes) makes verification deterministic and immune to tar/gzip header differences, and lets the installed directory on disk remain **self-verifiable** even after extraction:

1. **Signature payload:** `SHA-512` / Ed25519 over:
   ```text
   "gaymboiii-cartridge-v1\n" || raw_bytes(cartridge.pb)
   ```
2. **Manifest coverage:** `cartridge.pb` lists **every** payload file in the cartridge (`path`, `sha256`, `size_bytes`, `executable`).
3. **Verification rules (strict fail-closed):**
   - Reject path traversal (`..`, absolute paths, symlinks, hardlinks, device nodes, or unexpected extra files not listed in `cartridge.pb`).
   - Enforce archive size cap (e.g. 64 MB uncompressed / 32 MB compressed for SoftAP uploads; configurable) and file count cap to protect 1 GB RAM / SD space.
   - Look up `manifest.publisher_id` (or match `manifest.publisher_pubkey_hex`) against enabled entries in the device's `TrustedPublisher` keyring; verify `cartridge.sig` with Ed25519.
   - Verify SHA-256 and byte length of every file listed in `manifest.files`, plus verify `entrypoint` and `cover_path` exist in `manifest.files`.
   - Validate `min_os_api <= runtime.CurrentCartridgeAPI`.

---

## 4. Protobuf Schema (`proto/gaymboiii/v1/`)

### 4.1 New `proto/gaymboiii/v1/cartridge.proto`
Lives in `package gaymboiii.v1` alongside `settings.proto` so the entire handheld API shares one canonical protobuf namespace and descriptor (`/api/v1/descriptor.pb`):

```protobuf
syntax = "proto3";

package gaymboiii.v1;

option go_package = "github.com/aren55555/rg35xx-pro/internal/settingspb;settingspb";

enum CartridgeRuntime {
  CARTRIDGE_RUNTIME_UNSPECIFIED = 0;
  CARTRIDGE_RUNTIME_ELM_CANVAS_V1 = 1; // Compiled Elm JS bundle executed by embedded Node V8 host
  CARTRIDGE_RUNTIME_NATIVE_ARM64 = 2;  // Native linux/arm64 ELF binary
}

enum CartridgeCategory {
  CARTRIDGE_CATEGORY_UNSPECIFIED = 0;
  CARTRIDGE_CATEGORY_ARCADE = 1;
  CARTRIDGE_CATEGORY_EDUCATIONAL = 2;
  CARTRIDGE_CATEGORY_PUZZLE = 3;
  CARTRIDGE_CATEGORY_CREATIVE = 4;
}

message CartridgeFile {
  // Clean relative slash path inside the cartridge (e.g. "elm.js", "cover.png", "assets/level1.json").
  string path = 1;
  // Lowercase hex SHA-256 of the file contents.
  string sha256 = 2;
  uint64 size_bytes = 3;
  // True for native ARM64 binaries or helper executables.
  bool executable = 4;
}

message TitlePolicyDefaults {
  // Suggested default when first installed (e.g. true for educational titles).
  bool exempt_from_daily_limit = 1;
  uint32 earn_bonus_ratio_pct = 2;
  uint32 daily_limit_minutes = 3;
}

message CartridgeManifest {
  // Format version (currently 1).
  uint32 format_version = 1;
  // Stable lowercase slug matching ^[a-z0-9][a-z0-9-]*$ (e.g. "mount-diablo").
  string id = 2;
  // Display name shown on the Library shelf and Parent Portal.
  string title = 3;
  // Semver string (e.g. "1.2.0").
  string version = 4;
  // Monotonic integer version code for unambiguous upgrade comparison.
  uint32 version_code = 5;
  string summary = 6;
  string author = 7;
  CartridgeCategory category = 8;
  repeated string tags = 9;

  CartridgeRuntime runtime = 10;
  // Minimum rg-runtime cartridge API level required (currently 1).
  uint32 min_os_api = 11;
  // Relative path to entrypoint inside the cartridge (e.g. "elm.js" or "bin/game").
  string entrypoint = 12;
  // Relative path to 96x72 PNG cover art (default "cover.png").
  string cover_path = 13;
  // Optional sort priority hint for flagship ordering (0 = normal alphabetical, lower = earlier).
  int32 sort_weight = 14;

  // Source provenance (informational).
  string source_repo = 15;
  string source_commit = 16;
  int64 built_at_unix_sec = 17;

  // Publisher identity (matched against device TrustedPublisher keyring).
  string publisher_id = 18;
  string publisher_pubkey_hex = 19;

  // Suggested default parental policy applied once when the title is first installed.
  TitlePolicyDefaults policy_defaults = 20;

  // Exhaustive, path-sorted inventory of every payload file in the cartridge.
  repeated CartridgeFile files = 21;
}

// Static catalog index hosted on GitHub Pages / GitHub Releases.
message CartridgeCatalog {
  uint32 format_version = 1;
  string publisher_id = 2;
  string publisher_name = 3;
  string publisher_pubkey_hex = 4;
  int64 generated_at_unix_sec = 5;
  repeated CatalogEntry entries = 6;
}

message CatalogEntry {
  CartridgeManifest manifest = 1;
  // Direct HTTPS download URL to the .gbcart.tar.gz artifact.
  string download_url = 2;
  // SHA-256 of the outer .gbcart.tar.gz file (for download integrity before unpacking).
  string archive_sha256 = 3;
  uint64 archive_size_bytes = 4;
  // Optional HTTPS URL to the 96x72 cover.png for web/phone catalog browsing.
  string cover_url = 5;
}
```

### 4.2 Publisher Keyring in `proto/gaymboiii/v1/settings.proto`
Extend `UpdatePolicy` in `settings.proto` (preserving existing field numbers for wire compatibility):

```protobuf
message TrustedPublisher {
  string id = 1;                  // e.g. "aren55555-official"
  string name = 2;                // Human label shown in Parent Portal
  string ed25519_pubkey_hex = 3;  // 64 lowercase hex chars (32-byte Ed25519 public key)
  string catalog_url = 4;         // Optional static catalog URL for this publisher
  bool enabled = 5;               // Parent can temporarily disable a publisher without deleting it
  bool builtin = 6;               // True for the key compiled into rg-runtime (cannot be deleted)
}

message UpdatePolicy {
  string catalog_url = 1;         // Legacy / primary catalog URL
  string pinned_pubkey_hex = 2;   // Legacy single-key field (migrated into publishers[0])
  bool auto_check_on_parent_connect = 3;
  repeated TrustedPublisher publishers = 4;
}
```

- All enabled `TrustedPublisher` entries have equal permissions (both `elm-canvas-v1` and `native-arm64`).
- `rg-runtime` embeds your official public key as the default built-in `TrustedPublisher` (and supports an explicit dev-key override via `RG_DEV_PUBKEY` or dev build flag for local testing).

---

## 5. Authoring, Cover Art & Build Pipeline

### 5.1 Self-Describing Game Source (`cartridge.toml` + `cover.png`)
Each in-repo game (`games/times-table/`, `games/flag-quiz/`, `games/wave-lab/`) becomes self-describing:

```toml
# games/times-table/cartridge.toml
id = "times-table"
title = "Times Table"
version = "1.0.0"
version_code = 1
summary = "10x10 arcade multiplication mastery."
author = "GAYMBOIII"
category = "educational"
runtime = "elm-canvas-v1"
entrypoint = "elm.js"
cover = "cover.png"

[policy_defaults]
exempt_from_daily_limit = true
earn_bonus_ratio_pct = 50

[build]
# Optional asset globs to copy into the cartridge alongside the compiled entrypoint
assets = []
```

- `config/games.toml` becomes the clean **workspace/catalog build index** referencing local paths (`games/*`) or remote repos (`mount-diablo`), with optional local overlay files (`config/overrides/mount-diablo/{cartridge.toml,cover.png}`) for external repos that don't yet ship their own `cartridge.toml` + `cover.png`.
- **Bake & delete procedural covers:** A one-time export bakes the 4 existing 96×72 procedural pixel-art covers from [cmd/runtime/library.go](file:///home/aren55555/dev/rg35xx-pro/cmd/runtime/library.go#L492-L670) into real PNG files (`games/{times-table,flag-quiz,wave-lab}/cover.png` and `config/overrides/mount-diablo/cover.png`). Then all 4 procedural cover functions and the hardcoded `"mount-diablo"` sort rule are deleted from `cmd/runtime/library.go` (replaced by `manifest.sort_weight`, where `mount-diablo` sets `sort_weight = -100` if flagship-first ordering is desired).

### 5.2 CLI Commands (`cmd/gaymboiii-tool`)
- `gaymboiii-tool cartridge keygen --out <key.ed25519>` — Generate a publisher Ed25519 keypair (private key kept outside git; public key embedded/configured).
- `gaymboiii-tool cartridge pack [--config-dir config] [--key <privkey>] [--out-dir .build/cartridges]` — Build all enabled games (or `--id=<id>`), assemble `cartridge.pb`, sign `cartridge.sig`, and emit `.build/cartridges/<id>-<version>.gbcart.tar.gz`.
- `gaymboiii-tool cartridge inspect <file.gbcart.tar.gz>` — Print manifest metadata, file hashes, and signature status.
- `gaymboiii-tool cartridge verify <file.gbcart.tar.gz> --pubkey <hex>` — Run the exact same verification logic used on the handheld.
- `gaymboiii-tool cartridge catalog --dir .build/cartridges --base-url <https://...> --key <privkey> --out .build/catalog` — Emit signed `catalog.pb`, `catalog.json`, `catalog.sig`, and extracted `covers/<id>.png` ready for GitHub Releases + GitHub Pages.

---

## 6. On-Device `CartridgeStore` & Runtime Contract (`internal/cartridge`)

### 6.1 Store Operations
- **`List() ([]InstalledCartridge, error)`**: Scans `MUOS/gaymboiii/cartridges/*/cartridge.pb`, loads metadata + cover path + installed version + disk size. Optionally verifies integrity on load or launch.
- **`InstallArchive(r io.Reader, keyring Keyring) (InstalledCartridge, error)`**:
  1. Streams `.gbcart.tar.gz` into `staging/<uuid>/` while enforcing size/file/path limits.
  2. Parses `cartridge.pb` + `cartridge.sig`, verifies Ed25519 signature against enabled publishers in `keyring`, verifies every file's SHA-256 and size.
  3. Checks `min_os_api <= CurrentCartridgeAPI` and verifies upgrade rules (allow same/newer version; optionally allow force-reinstall).
  4. Atomically swaps `staging/<uuid>/` → `cartridges/<id>/` (moving any previous version to `staging/<id>.old`, renaming new into place, then removing `.old` and calling `sync`). Never touches `saves/<id>/`.
  5. Seeds `TitlePolicy` in `settings.Store` if this is a brand-new `id` (applying `manifest.policy_defaults`), preserving existing parent settings on upgrades.
  6. Triggers `OnCartridgesChanged` callback so the Library shelf reloads immediately.
- **`Uninstall(id string, deleteSaves bool) error`**:
  - Removes `cartridges/<id>/` (and optionally `saves/<id>/`, defaulting to `false`).
  - Prunes or marks uninstalled in `settings.Store`, triggers `OnCartridgesChanged`.

### 6.2 Runtime Execution Contract
- **Library filtering & sorting:** `cmd/runtime/library.go` builds shelf entries from `CartridgeStore.List()`, filtered by `TitlePolicy.enabled` from `settings.Store`, sorted by `(sort_weight, title, id)`. Whenever Parent Connect installs, uninstalls, or toggles a title's `enabled` flag, the Library shelf refreshes live on the next frame.
- **`elm-canvas-v1` launch:** Passes `cartridgeDir`, `saveDir` (`MUOS/gaymboiii/saves/<id>`), and `ExtraFlags` (`theme`, `cartridgeVersion`, `assetsDir`) to `elmhost`.
- **`native-arm64` launch (ready for V2):**
  - Verifies entrypoint executable hash; if on exFAT (`noexec` mount), copies binary into `/tmp/gaymboiii-run/<id>/` with `chmod 0755`.
  - Sets standard environment variables: `GAYMBOIII_CARTRIDGE_DIR`, `GAYMBOIII_SAVE_DIR`, `GAYMBOIII_THEME`, `GAYMBOIII_ASSETS_DIR`, and launches via clean handoff of SDL2 display/audio.

---

## 7. Parent Portal API & Remote-Fetch Path

### 7.1 Stage 2: Phone-as-Courier (Connect RPC SoftAP Portal)
Canonical Connect RPC service (`service ParentService` in `proto/gaymboiii/v1/parent.proto`, generated via `buf` + `protoc-gen-connect-go` at `/gaymboiii.v1.ParentService/<Method>`), authenticated via `X-Parent-Token` / `Authorization: Bearer`:

| Connect RPC / Asset | Transport | Purpose |
| --- | --- | --- |
| `ParentService/ListCartridges` | Connect JSON / Binary Proto | List installed cartridges (`CartridgeManifest`, size, enabled state, `cover_url`) |
| `ParentService/InstallCartridge` | Connect Binary Proto / JSON | Upload & install `.gbcart.tar.gz` (`bytes archive_gz`); returns typed Connect errors (`CodePermissionDenied` for untrusted/bad sig, `CodeInvalidArgument` for corrupt archive) |
| `ParentService/UninstallCartridge` | Connect JSON / Binary Proto | Uninstall cartridge (`delete_saves` defaults to `false`) |
| `ParentService/GetSettings` / `UpdateSettings` | Connect JSON / Binary Proto | Canonical `DeviceSettings` + `TrustedPublisher` keyring CRUD |
| `GET /api/v1/cartridges/{id}/cover.png` | HTTP PNG | Serve the cartridge's 96×72 `cover.png` for `<img>` rendering in the Parent Portal UI |
| `GET /api/v1/descriptor.pb` | HTTP Protobuf | Compiled `FileDescriptorSet` for `settings.proto`, `cartridge.proto`, and `parent.proto` (`buf curl` ready) |

**Parent Portal UI additions:**
- **Cartridges tab/section:** Shows installed cartridges with their real `cover.png`, version, size, publisher badge, enable/disable toggle, and Uninstall button; plus an **"Install `.gbcart.tar.gz`"** file picker button with live upload & verification feedback.
- **Trusted Publishers section:** Shows the built-in publisher key (locked) and lets a parent add/toggle/remove additional Ed25519 publisher keys (by paste or QR scan).

### 7.2 Future Stage 3: Home-Wi-Fi OTA (`NETWORK_MODE_PARENT_OTA`)
Zero rework to the cartridge layer:
1. Parent triggers "Check for Updates" in the Parent Portal (using saved `home_wifi` + `publishers[*].catalog_url`).
2. Handheld temporarily connects to `home_wifi`, fetches each publisher's signed `catalog.pb` + `catalog.sig`, verifies against the keyring, and diffs versions against `CartridgeStore.List()`.
3. Parent taps Install/Update → handheld downloads `.gbcart.tar.gz`, verifies outer `archive_sha256`, and calls the exact same `CartridgeStore.InstallArchive(...)` → tears down Wi-Fi back to offline mode.

---

## 8. Two-Stage Rollout Plan

### Stage 1 — Cartridge Format, Keyring, Store, 4-Game Migration & `MUOS/gaymboiii/` Layout
1. Add `proto/gaymboiii/v1/cartridge.proto` and add `TrustedPublisher` keyring to `proto/gaymboiii/v1/settings.proto`; run `just proto`.
2. Build `internal/cartridge` (`pack`, `sign`, `verify`, `keyring`, `store`, atomic `InstallArchive`, `Uninstall`, `List`) with full unit + race tests (tampered file, wrong key, path traversal, symlink attack, upgrade preserving saves, uninstall preserving/deleting saves).
3. Bake the 4 existing procedural covers to 96×72 `cover.png` files, add `cartridge.toml` for `times-table`, `flag-quiz`, `wave-lab` + local override for `mount-diablo`, and remove all game-specific cover/sorting code from `cmd/runtime/library.go`.
4. Add `gaymboiii-tool cartridge` CLI subcommands (`keygen`, `pack`, `inspect`, `verify`, `catalog`).
5. Update `cmd/runtime`, `internal/settings`, `runtime/mux_launch.sh`, and `justfile` (`deploy`, `deploy-adb`) to use `/mnt/mmc/MUOS/gaymboiii/{cartridges,saves,config}/` with automatic legacy settings migration and `TitlePolicy.enabled` shelf filtering.
6. Verify end-to-end on the **Black dev RG35XX Pro** over ADB (`just deploy-adb`).

### Stage 2 — Parent Portal Upload, Keyring UI, Live Hot-Reload & Static Catalog
1. Add `/api/v1/cartridges` (`GET`, `POST`, `DELETE`, `cover.png`) to `internal/parentconn` wired directly into `CartridgeStore`.
2. Wire live Library shelf hot-reload in `cmd/runtime/main.go` so installing, uninstalling, or toggling a title via Parent Connect updates the handheld shelf immediately without restarting `rg-runtime`.
3. Add the **Cartridges** (upload/install/uninstall + covers) and **Trusted Publishers** keyring UI to the Parent Portal web page.
4. Add `gaymboiii-tool cartridge catalog` + a tiny static GitHub Pages HTML catalog template so parents can download `.gbcart.tar.gz` files cleanly from Safari/Chrome on a phone and push them over SoftAP.
5. Verify end-to-end on the **Black dev RG35XX Pro**: upload a freshly packed `.gbcart.tar.gz` from a phone (and via `curl`) over SoftAP and watch it appear live on the handheld Library shelf.

---

## 9. Future Tasks (Indie Cartridge Portability & Seamless Discovery)

Tracked backlog items for making GAYMBOIII cartridges fully indie-ready and removing Wi-Fi/setup friction:

1. **Save Persistence Port for `elm-canvas-v1`:**
   - Wire a `saveState` outgoing port + `savedState` init flag in `internal/elmhost/host.go` backed atomically by `<saveDir>/state.json` (size-capped, e.g. 64 KB) so Elm cartridges can persist high scores, unlocks, and progress across sessions.
2. **Sandbox `elm-canvas-v1` Execution:**
   - Run third-party `elm.js` bundles inside an isolated Node `vm.Context` without `require`, `process`, or `fs` in scope so community cartridges are isolated even beyond Ed25519 publisher trust.
3. **Fix `native-arm64` KMSDRM / SDL2 Handoff:**
   - Suspend/release `rg-runtime`'s SDL2 video master and audio device before `exec.Command` in `launchNativeCartridge` (`cmd/runtime/main.go`) and re-acquire cleanly on child exit so native ARM64 SDL2 cartridges work on real Linux KMSDRM hardware without contention.
4. **Indie Local Play-Testing Loop:**
   - Publish prebuilt `gaymboiii-tool` + `rg-runtime` GitHub Release binaries (macOS/Linux) and/or ship a browser-based `elm-canvas-v1` player (usable both via `gaymboiii-tool cartridge play` and for instant previews on `https://games.arenpatel.com/`).
5. **`wasm-canvas-v1` Portable Runtime (`wazero`):**
   - Add a pure-Go WebAssembly cartridge runtime (`384×240` framebuffer, 12-button gamepad, chiptune synth, save state ABI) so outside developers in Rust, C, Zig, TinyGo, or AssemblyScript can ship 100% portable, sandboxed, 60 FPS cartridges that retain the GAYMBOIII OS `(M)` menu, Volume HUD, and play-time enforcement.
6. **Seamless Feed Discovery & Transfer to Console Setup:**
   - Revisit zero-friction feed onboarding (Home Wi-Fi single-QR + curated Community Directory RSS feed inside Console Setup, and/or split-route SoftAP + phone cellular relay so Console Setup can fetch `https://` feeds directly from the phone without switching tabs or copy-pasting).
