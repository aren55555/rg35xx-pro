# GAYMBOIII Roc Cartridge Starter (`wasm-canvas-v1`)

A pure functional, zero-Node WebAssembly starter game for GAYMBOIII (384x240 @ 60 FPS).

## Quick Start

1. Copy this folder to `games/my-roc-game/`.
2. Edit `cartridge.toml` (`id`, `title`, `esrb_rating`, `summary`) and replace `cover.png` (96x72 PNG).
3. Edit `src/main.roc` (`init`, `update`, `render`, `sprites`, `audio`).
4. Build to a sandboxed WebAssembly cartridge:
   ```bash
   roc build --target=wasm32 --opt=speed --wasm-stack-size=262144 src/main.roc --output=game.wasm
   ```
5. Register in `config/games.toml` with `runtime = "wasm-canvas-v1"` and `entrypoint = "game.wasm"`, then pack & sign with `just pack-cartridges`.
