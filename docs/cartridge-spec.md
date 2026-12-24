# GAYMBOIII Cartridge Specification (v1)

A **GAYMBOIII Cartridge** is a self-contained, cryptographically signed `.gbcart.tar.gz` game package that installs atomically onto any **GAYMBOIII** (RG35XX Pro) handheld via SD card, USB ADB, Parent Connect SoftAP upload (Connect RPC `InstallCartridge`), or a static GitHub Releases / GitHub Pages catalog — with **zero runtime code changes**.

Starter templates live right alongside this spec:
- **Roc WebAssembly (`wasm-canvas-v1`, recommended — zero Node, sandboxed):** [`templates/cartridge-roc/`](../templates/cartridge-roc/)
- **Elm Canvas (`elm-canvas-v1`):** [`templates/cartridge-elm/`](../templates/cartridge-elm/)
- **Native ARM64 (`native-arm64`):** [`templates/cartridge-native/`](../templates/cartridge-native/)

---

## 1. Quick Start: Creating a New Cartridge

```bash
# 1. Copy the Elm starter template (or create a standalone repo with the same layout)
cp -r templates/cartridge-elm games/my-game

# 2. Edit games/my-game/cartridge.toml (set unique id, title, summary, category)
#    and replace games/my-game/cover.png with your 96x72 PNG artwork.

# 3. Register it in config/games.toml (or build/pack standalone with gaymboiii-tool):
#    [[games]]
#    id = "my-game"
#    title = "My Game"
#    path = "games/my-game"
#    runtime = "elm-canvas-v1"
#    entrypoint = "elm.js"
#    enabled = true

# 4. Generate a publisher Ed25519 keypair once (stored outside git at ~/.config/gaymboiii/publisher.ed25519)
just cartridge-keygen

# 5. Compile, pack, sign, verify, and test locally!
just build-games --offline
just pack-cartridges --id=my-game
mise exec -- go run ./cmd/gaymboiii-tool cartridge inspect .build/cartridges/my-game-0.1.0.gbcart.tar.gz
mise exec -- go run ./cmd/gaymboiii-tool cartridge verify .build/cartridges/my-game-0.1.0.gbcart.tar.gz
```

---

## 2. Source Layout (`cartridge.toml` + `cover.png`)

Every cartridge repository or directory contains:

```text
my-game/
├── cartridge.toml        # Canonical authoring metadata (compiled into cartridge.pb)
├── cover.png             # 96x72 PNG cartridge label shown on the Library shelf & Parent Portal
├── elm.json              # (elm-canvas-v1) Elm 0.19.1 project manifest
├── src/
│   ├── Main.elm          # (elm-canvas-v1) Game logic compiled to elm.js
│   └── Ports.elm         # (elm-canvas-v1) Standard port contract
└── assets/               # (optional) Any extra sprites, levels, audio, or fonts listed in [build].assets
```

### `cartridge.toml` Reference

```toml
# Required fields
id = "my-game"              # Lowercase slug matching ^[a-z0-9][a-z0-9-]*$ (globally unique per console)
title = "My Game"           # Display name shown on the Library shelf & Parent Portal
version = "1.0.0"           # Semver string shown to parents
version_code = 1            # Monotonic positive integer (>= 1) for unambiguous upgrades
esrb_rating = "E"           # REQUIRED ESRB rating: "E" | "E10+" | "T" | "M" | "RP"
runtime = "elm-canvas-v1"   # "elm-canvas-v1" or "native-arm64"
entrypoint = "elm.js"       # Relative path to the built entrypoint inside the cartridge

# Recommended metadata
summary = "Short 1-sentence description for catalogs and Parent Portal."
author = "Your Studio"
category = "arcade"         # "arcade" | "educational" | "puzzle" | "creative"
content_descriptors = []    # Optional ESRB descriptors, e.g. ["Mild Fantasy Violence"]
tags = ["retro", "action"]
cover = "cover.png"         # Relative path to 96x72 PNG (default: "cover.png")
min_os_api = 1              # Minimum rg-runtime cartridge API level required (currently 1)
sort_weight = 0             # Shelf ordering hint (lower sorts earlier; 0 = alphabetical)

# Optional suggested parental controls applied ONCE on first install
# (existing parent overrides are preserved across upgrades)
[policy_defaults]
exempt_from_daily_limit = false
earn_bonus_ratio_pct = 0    # 0..500 (% of minutes credited as bonus arcade time)
daily_limit_minutes = 0     # 0 = inherit global daily limit

# Optional extra asset globs (relative to source dir) bundled into the cartridge
[build]
assets = ["assets/*.json", "assets/levels/*.dat"]
```

### ESRB Age Ratings (Required)
Every cartridge **must** set `esrb_rating` in `cartridge.toml` (enforced by both `gaymboiii-tool cartridge pack` and `rg-runtime` installation verification):

| Value | Meaning | Typical Examples |
| --- | --- | --- |
| `"E"` | **Everyone** | Educational games, puzzles, creative toys, non-violent arcade |
| `"E10+"` | **Everyone 10+** | Mild cartoon/fantasy violence (e.g., retro action-adventure) |
| `"T"` | **Teen** | Action games with stronger combat or themes |
| `"M"` | **Mature 17+** | Mature content |
| `"RP"` | **Rating Pending** | Work-in-progress / unrated prototype builds |

Include `content_descriptors` (e.g. `["Mild Fantasy Violence"]`) whenever applicable — they are surfaced directly to parents in both the Parent Portal and static catalog page before loading.

### Cover Art (`cover.png`)
- **Resolution:** `96 × 72` pixels (4:3 aspect ratio, matching the Library cartridge inset window). Larger PNGs are downscaled automatically, but pixel-exact `96 × 72` PNGs render sharpest.
- Rendered with crisp nearest-neighbor pixels both on the handheld's `384 × 240` Library shelf and in the Parent Portal & static catalog HTML.

---

## 3. Binary Package Format (`.gbcart.tar.gz`)

The distributable artifact is a deterministic gzip-compressed tar archive named `<id>-<version>.gbcart.tar.gz`:

```text
cartridge.pb          # Deterministic binary protobuf gaymboiii.v1.CartridgeManifest
cartridge.sig         # Raw 64-byte Ed25519 signature
cover.png             # Required 96x72 cover art (listed in cartridge.pb files)
<entrypoint>          # Required entrypoint (e.g. elm.js or bin/game; listed in cartridge.pb files)
<assets...>           # Optional payload files (every file MUST be listed in cartridge.pb files)
```

### Verification & Security Rules (Enforced Fail-Closed on Handheld)
1. **Domain-separated Ed25519 signature:** `cartridge.sig` signs:
   ```text
   "gaymboiii-cartridge-v1\n" || raw_bytes(cartridge.pb)
   ```
   The public key must match an **enabled** `TrustedPublisher` on the device's keyring (`DeviceSettings.network.update_policy.publishers`, which includes the built-in official key plus any parent-added keys).
2. **Exact 1:1 file inventory:** Every payload file in the archive must appear in `cartridge.pb`'s `files` list with an exact **SHA-256** and **byte size** match. Extra unverified files, missing files, symlinks, hardlinks, absolute paths, and `..` path traversal entries are rejected.
3. **Resource caps:** Default limits are `64 MiB` compressed, `128 MiB` uncompressed, and `512` files per cartridge.
4. **Atomic install & save isolation:**
   - Verified into `/mnt/mmc/MUOS/gaymboiii/staging/`, then atomically swapped into `/mnt/mmc/MUOS/gaymboiii/cartridges/<id>/`.
   - Persistent save data lives separately in `/mnt/mmc/MUOS/gaymboiii/saves/<id>/` — upgrades never touch saves, and uninstalling preserves saves by default.

Schema source of truth: [`proto/gaymboiii/v1/cartridge.proto`](../proto/gaymboiii/v1/cartridge.proto)

---

## 4. Runtime Contract: `elm-canvas-v1`

- **Logical Canvas:** `384 × 240` pixels (scaled cleanly to the RG35XX Pro's `640 × 480` IPS display).
- **Target Frame Rate:** 60 FPS (`16.67 ms` budget; runs in pinned Node.js 22 V8 JIT on Allwinner H700 Cortex-A53).
- **Entrypoint:** Standard `elm make src/Main.elm --optimize --output=elm.js`.

### Init Flags Passed by `rg-runtime`
Your `Browser.element` `init : D.Value -> ( Model, Cmd Msg )` receives a JSON object:

| Field | Type | Description |
| --- | --- | --- |
| `theme` | `string` | Active GAYMBOIII OS colorway: `"purple"`, `"ruby"`, `"teal"`, `"stealth"`, or `"forest"` |
| `seed` | `int` | Optional positive integer RNG seed |
| `debug` | `bool` | Developer debug flag |
| `cartridgeDir` | `string` | Absolute path to this installed cartridge directory (read-only assets) |
| `saveDir` | `string` | Absolute path to this cartridge's persistent writable save directory |

### Standard Ports (`src/Ports.elm`)
- **`port sprites : E.Value -> Cmd msg`** *(sent once at startup)*:
  `{ palette: { "a": "#ff00aa", ... }, sprites: [ { id: "hero", rows: ["..aa..", ...], pal: { ... } } ] }`
- **`port frame : E.Value -> Cmd msg`** *(sent every frame)*:
  `{ draws: [ ... ], sfx: ["jump", "coin"], muted: false }`
  Supported 6 draw primitives in `draws`:
  - `["r", x, y, w, h, color]` — filled rectangle
  - `["s", spriteId, x, y, anchor, flip, flash, scale]` — sprite (`anchor`: `0`=top-left, `1`=bottom-center, `2`=center)
  - `["t", text, x, y, color, align, scale]` — crisp 5×7 pixel text (`align`: `0`=left, `1`=center, `2`=right)
  - `["c", x, y, radius, color, filled]` — circle
  - `["l", x1, y1, x2, y2, thickness, color]` — line
  - `["a", alpha]` — global draw alpha (`0.0..1.0`)
- **`port music : String -> Cmd msg`**:
  Selects a built-in chiptune loop (`"none"`, `"hub"`, `"boss"`, `"win"`, etc.).
- **`port audio : E.Value -> Cmd msg`** *(optional, SynthLab)*:
  Real-time multi-oscillator synth parameters (see [`games/wave-lab/`](../games/wave-lab/)).
- **`port gamepads : (D.Value -> msg) -> Sub msg`**:
  Array of player pad snapshots: `[{ left, right, up, down, a, b, x, y, l, r, start, select }]`.

### Built-in Chiptune SFX Cues (`frame.sfx`)
`jump`, `djump`, `punch`, `swish`, `sword`, `gun`, `rocket`, `boom`, `laser`, `hurt`, `coin`, `diamond`, `heart`, `pickup`, `enemyDie`, `ko`, `roar`, `clear`, `breath`, `freeze`, `zap`, `stomp`, `select`, `click`, `shoot`, `crumble`, `cash`, `jet`, `win`, `horn`, `lane`, `boost`, `hub`, `crash`, `ui_move`, `ui_tick`, `ui_open`, `ui_back`, `ui_locked`, `ui_launch`.

---

## 4b. Runtime Contract: `wasm-canvas-v1` (Zero-Node Sandboxed WebAssembly)

- **Logical Canvas:** `384 × 240` pixels @ locked **60 FPS** (executed inside pure-Go **`wazero`** ARM64 JIT on the handheld, and native `WebAssembly.instantiate` in the browser at `games.arenpatel.com`).
- **Sandbox Guarantee:** Zero Node.js, zero WASI, zero filesystem/network/exec imports, hard **32 MiB** linear memory cap, and **250 ms** per-frame timeout. Cartridges may *only* import functions from the `"gb"` host module (`draw_rect`, `draw_circle`, `draw_line`, `draw_text`, `draw_sprite`, `set_alpha`, `play_sfx`, `set_music`, `register_sprites_json`, `register_audio_json`, `panic`, `dbg`) and export `memory`, `gb_init(seed, theme_id)`, and `gb_step(dt_ms, pad0_mask, lx, ly, rx, ry)`.
- **Recommended Authoring (Roc 0.1.0):** Use [`platforms/gaymboiii-roc/`](../platforms/gaymboiii-roc/) (see [`templates/cartridge-roc/`](../templates/cartridge-roc/) and [`games/star-catcher/`](../games/star-catcher/)). Authors write pure functional `init`, `update`, and `render` with typed `Canvas`, `Color`, `Input`, `Sprite`, and `Audio` APIs — zero C/Zig/JSON boilerplate — and compile with:
  ```bash
  roc build --target=wasm32 --opt=speed --wasm-stack-size=262144 src/main.roc --output=game.wasm
  ```

---

## 5. Runtime Contract: `native-arm64`

- **Target ABI:** `linux/arm64` (`aarch64`) ELF binary dynamically linked against `glibc <= 2.36` and `libSDL2-2.0.so.0 <= 2.26.5` (matches `containers/arm64-builder.Containerfile`, forward-compatible with muOS 2606.0's `glibc 2.44` + `SDL 2.28.5`).
- **Execution:** Because SD cards use exFAT (`noexec`), `rg-runtime` stages the verified executable into `/tmp/gaymboiii-run/<id>/` with mode `0755` and runs it with working directory set to the installed cartridge root.
- **Environment Variables Provided:**
  - `GAYMBOIII_CARTRIDGE_ID` — cartridge slug
  - `GAYMBOIII_CARTRIDGE_DIR` — installed cartridge directory (read-only bundled assets)
  - `GAYMBOIII_SAVE_DIR` — isolated persistent writable save directory
  - `GAYMBOIII_THEME` — active colorway (`purple`, `ruby`, `teal`, `stealth`, `forest`)
- **Exiting:** Exit cleanly (`0`) to return the player to the GAYMBOIII Library shelf.

---

## 6. Signing, RSS 2.0 Distribution & Third-Party Publishing

Remote game discovery on GAYMBOIII uses **standard RSS 2.0 (`feed.xml`)** — just like podcasts distribute audio files via `<enclosure>` — extended with a lightweight `gb:` XML namespace (`https://games.arenpatel.com/ns/cartridge/1.0`) and an Ed25519 `<gb:signature>`.

### RSS 2.0 Feed Format (`feed.xml`)
```xml
<?xml version="1.0" encoding="UTF-8"?>
<rss version="2.0" xmlns:gb="https://games.arenpatel.com/ns/cartridge/1.0">
  <channel>
    <title>My Studio</title>
    <link>https://my-studio.github.io/my-games/</link>
    <description>Signed GAYMBOIII cartridges published by My Studio.</description>
    <lastBuildDate>Mon, 22 Dec 2026 19:00:00 +0000</lastBuildDate>
    <gb:publisherId>my-studio</gb:publisherId>
    <gb:pubkey>64-char-lowercase-hex-ed25519-pubkey</gb:pubkey>
    <gb:signature>128-char-hex-ed25519-signature</gb:signature>
    <item>
      <title>My Game</title>
      <guid isPermaLink="false">my-game@1.0.0</guid>
      <description>Short summary shown in Parent Portal.</description>
      <enclosure url="https://github.com/you/repo/releases/download/cartridges-latest/my-game-1.0.0.gbcart.tar.gz" length="48210" type="application/gzip"/>
      <gb:id>my-game</gb:id>
      <gb:version>1.0.0</gb:version>
      <gb:versionCode>1</gb:versionCode>
      <gb:esrb>E</gb:esrb>
      <gb:category>arcade</gb:category>
      <gb:runtime>elm-canvas-v1</gb:runtime>
      <gb:sortWeight>50</gb:sortWeight>
      <gb:cover url="covers/my-game.png"/>
      <gb:sha256>sha256-hex-of-gbcart-tar-gz</gb:sha256>
    </item>
  </channel>
</rss>
```

- **Self-contained & Signed:** `<gb:signature>` is a hex-encoded 64-byte Ed25519 signature over the domain-separated canonical payload (`gaymboiii-rss-v1\n` + publisher ID/pubkey + sorted item lines), so `feed.xml` works as a single file at any HTTPS URL and survives XML formatting changes while preventing feed tampering.
- **Standard RSS Reader Compatible:** Parents and players can also subscribe to `feed.xml` in any normal RSS reader (NetNewsWire, Feedly, Reeder) to be notified when new games drop.

### Publishing Your Own RSS Game Feed for Free on GitHub (Releases + Pages)
You can host your own third-party GAYMBOIII RSS game feed with zero server cost:

1. **Create a public GitHub repository** for your game(s) and generate your own Ed25519 publisher keypair:
   ```bash
   gaymboiii-tool cartridge keygen --out ~/.config/gaymboiii/my-studio.ed25519
   ```
   - Save the **private key** outside git (or in a GitHub Actions secret like `GAYMBOIII_SIGNING_KEY_HEX` for automated publishing — see [`.github/workflows/publish-catalog.yml`](../.github/workflows/publish-catalog.yml)).
   - Share your **RSS Feed URL** (`https://<you>.github.io/<repo>/feed.xml`) and **64-char hex public key** with parents so they can add you to their handheld's **Trusted Game Publishers**.
2. **Pack, sign, and generate `feed.xml`:**
   ```bash
   gaymboiii-tool cartridge pack --key ~/.config/gaymboiii/my-studio.ed25519 --publisher-id my-studio
   gaymboiii-tool cartridge catalog \
     --dir .build/cartridges \
     --base-url https://github.com/<you>/<repo>/releases/download/cartridges-latest \
     --site-url https://<you>.github.io/<repo>/ \
     --key ~/.config/gaymboiii/my-studio.ed25519 \
     --publisher-id my-studio \
     --publisher-name "My Studio" \
     --out-dir .build/catalog
   ```
3. **Host on GitHub:**
   - Upload `.build/cartridges/*.gbcart.tar.gz` to a GitHub Release (`cartridges-latest` or versioned tag).
   - Enable **GitHub Pages** (`Settings → Pages → Source: GitHub Actions`) and deploy `.build/catalog/` (`feed.xml`, `index.html`, `covers/*.png`).
4. **Test locally on LAN before publishing:**
   ```bash
   gaymboiii-tool cartridge serve --dir .build/cartridges --key ~/.config/gaymboiii/my-studio.ed25519
   ```
   Paste the printed LAN `http://<lan-ip>:8090/feed.xml` URL into the Parent Portal → **Safety → Advanced & Backup → Custom Game RSS Feed URL**.

### Installing on Any GAYMBOIII Handheld (Parent-Controlled via Connect RPC)
1. **Trust the publisher (once, for third-party feeds):** Open **`M` → Parent Connect** on the handheld, open the Parent Portal on a phone, and add the publisher's 64-character hex Ed25519 public key + RSS Feed URL under **Safety → Advanced & Backup → Trusted Game Publishers**.
2. **Load a cartridge (two ways):**
   - **Remote RSS Discovery (Home Wi-Fi Parent mode):** Go to **Games → Check for New Games** (`ParentService/DiscoverCartridges`), review the ESRB rating + summary, and tap **Add** (`ParentService/InstallRemoteCartridge`).
   - **Offline SoftAP Upload (Phone-as-Courier):** Download `<id>-<version>.gbcart.tar.gz` to the phone from the publisher's web page or RSS enclosure, join `GAYMBOIII-*`, and tap **Games → Add Game File** (`ParentService/InstallCartridge`).
   - Either way, the handheld verifies the Ed25519 signature + SHA-256 digests and hot-loads the cartridge immediately onto the Library shelf without rebooting.
