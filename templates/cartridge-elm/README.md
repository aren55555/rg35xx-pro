# GAYMBOIII Elm Cartridge Starter Template

Minimal `elm-canvas-v1` starter cartridge following [`docs/cartridge-spec.md`](../../docs/cartridge-spec.md).

## Build & Pack

```bash
# Copy to games/<your-slug> (or a standalone repo)
cp -r templates/cartridge-elm games/my-game

# Compile Elm entrypoint
(cd games/my-game && elm make src/Main.elm --optimize --output=../../.build/games/my-game/elm.js)

# Or register in config/games.toml and run:
just build-games --offline
just pack-cartridges --id=my-game
```
