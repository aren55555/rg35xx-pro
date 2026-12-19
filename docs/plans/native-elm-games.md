# Post-Christmas Plan: Native ARM64 Execution for Elm-Ergonomic Games

**Status:** Post-Christmas V2 R&D Plan (V1 ships with pinned offline Node.js 22 V8 JIT, hardware-verified at 50–57 FPS on RG35XX Pro)  
**Goal:** Keep the developer ergonomics of writing pure functional games in **Elm** (exhaustive pattern matching, zero runtime exceptions, TEA state loops, instant browser preview) while eliminating the embedded JavaScript VM (`bin/node`, ~116 MB on SD / ~45 MB RAM) in favor of true **native `linux/arm64` binaries** running at locked **60.0 FPS** with **<200 ms cold boot**.

---

## 1. Baseline Hardware Benchmarks (Measured on Real RG35XX Pro)

Target SoC: **Allwinner H700** (4× Cortex-A53 ARMv8.0-A @ 1.5–1.8 GHz, 1 GB RAM, 640×480 IPS, Mali-G31 MP2).  
Workload: **Mount Diablo** (`10,027` lines of Elm 0.19.1 across 14 modules → `512 KB` `elm.js`, 169 baked pixel-art sprites, 6 draw primitives over `Ports.elm`).

| Runtime Engine | Execution Model | Cold / Warm Boot | Elm Step (`avg_elm_ms`) | Go Render (`avg_render_ms`) | Measured FPS | Notes |
| --- | --- | --- | --- | --- | --- | --- |
| `goja` (pure Go) | JS interpreter | — | ~90–100 ms (est.) | ~7 ms | ~10 FPS | `12.8 ms/frame` on Apple A18 Pro |
| `quickjs-go` (CGo) | C bytecode interpreter | `36.1s` | `68.19 ms` | `6.59 ms` | **13.2 FPS** | 93.65% CPU in interpreter loop |
| **`bin/node` 22.22.1 (V1)** | **V8 12.4 ARM64 JIT** | **`8.5s` / `2.3s`** | **`9.0–10.7 ms`** | **`7.4–8.3 ms`** | **50–57 FPS** | Works reliably today; ~116 MB binary, ~45 MB RSS |
| **V2 Native Target** | **Native `aarch64` ELF** | **< 0.3s** | **< 2.0 ms** | **< 4.0 ms** | **Locked 60.0 FPS** | Single ~3–8 MB binary, zero JS VM |

Key architectural takeaway: `rg-runtime` **already implements 100% of the platform natively in Go + SDL2** (`internal/renderer`, `internal/audio`, `internal/fb`, `internal/sdl`). Only the pure game logic (`init` / `update` / `render` draw-list generation) currently runs inside JS.

---

## 2. Quick Wins on the Current Architecture (Before Any Compiler Work)

Even before removing the JS VM, two low-risk optimizations can push V1 from 50–57 FPS to a locked **60.0 FPS** on Cortex-A53:

1. **Dual-core pipelining (`cmd/runtime`):**
   - Currently `elm.Step()` (`~10 ms`) and `rend.Render() + host.Present()` (`~8 ms`) run sequentially on 1 core (`~18 ms > 16.67 ms` budget).
   - Double-buffering the `[]DrawCmd` slice lets Core 1 run `elm.Step(N+1)` while Core 2 renders + presents Frame `N`, dropping effective frame wall-time to `max(10 ms, 8 ms) ≈ 10–11 ms` (solid **60.0 FPS** with 1 frame of latency, or optimize `renderer.go` opaque blits to ~3 ms).
2. **`elm-optimize-level-2` in `internal/builder`:**
   - Drop-in post-processor over `elm make --optimize` that unboxes records/tuples and inlines curried calls, typically cutting Elm JS CPU & GC overhead by **30–50%** with zero source changes.

---

## 3. Native Compilation Paths (Ranked for V2 Spikes)

### Path A — AOT Compile `elm.js` with Meta's Static Hermes (`shermes`) *(Zero Elm Changes)*
- **Pipeline:** `src/*.elm` → `elm make --optimize` → (`elm-optimize-level-2`) → `shermes -O -emit-c` → `aarch64-linux-gnu-gcc` → native ELF (or `libgame.so` loaded directly by Go/CGo with zero pipe serialization!).
- **Why it fits Elm unusually well:**
  - Elm's generated ES5 JS is exceptionally regular: no `eval`, no `with`, no dynamic `this`/prototype mutation, fixed-arity `$author$project$...` functions, and integer-tagged ADTs (`{$: 0, a: ..., b: ...}`).
  - A small AST pass on `elm.js` can emit Flow/TypeScript type annotations for `shermes` so hot physics/math loops compile to unboxed native C instead of boxed `SHLegacyValue` calls.
- **Pros:** 100% standard Elm workflow & browser builds untouched; no Node binary; instant startup; C-level FFI directly into `internal/renderer` (eliminates stdin/stdout serialization too!).
- **Risks / Open Questions:**
  - Cross-compiling `shermes` + `libhermes` for Cortex-A53 (ARMv8.0-A, glibc 2.36/2.44).
  - Unannotated polymorphic Elm closures still use Hermes GC — must benchmark actual `avg_elm_ms` on Cortex-A53 before committing.

### Path B — Focused Elm AST → Go (or C) Transpiler for the `Ports.elm` Contract
- **Pipeline:** `src/*.elm` → parsed via `elm-syntax` (or `elm-compiler` AST dump) → codegen targeting a thin pure-functional Go or C runtime → compiled directly into `rg-runtime` (single ~6 MB static/minimal ELF binary!).
- **Why it's tractable here:**
  - Games targeting our handheld don't use DOM/HTML/CSS/HTTP/Task/Browser navigation — only pure Elm types (`Int`, `Float`, `String`, `Bool`, `List`, `Array`, `Dict`, `Set`, `Maybe`, tuples, records, custom types) + our tiny 4-port contract (`sprites`, `frame`, `music`, `gamepads`).
  - We already have `sim/Sim.elm` and golden frame tests in `internal/elmhost` to verify bit-for-bit parity between the browser Elm build and the transpiled native build.
- **Pros:** Zero external VM or GC framework (Go's GC or C arena allocator); single ~6 MB binary; <100 ms cold boot; <1–2 ms/frame on Cortex-A53; 100% standard Elm authoring + web builds.
- **Risks:** Non-trivial compiler engineering (tail-call elimination, currying/closures, parametric polymorphism, `elm/core` stdlib subset). Best built incrementally against Mount Diablo as the golden test suite.

### Path C — **Roc** (`roc-lang.org`) for Future Games *(Elm Ergonomics + Native LLVM)*
- **Pipeline:** `src/*.roc` + custom `rg35xx-platform` (C/Go host) → `roc build --target linux-arm64` (native ELF) AND `roc build --target wasm32` (browser preview).
- **Why it stands out:**
  - Created by Elm core contributor Richard Feldman with nearly identical syntax, Hindley-Milner type inference, exhaustive `when` matching, and pure functional ergonomics.
  - Compiles natively via **LLVM** to ARM64 machine code with **Perceus reference counting + opportunistic in-place mutation** (functional purity in source, zero-allocation mutation at runtime, zero GC stutter).
  - Roc's **Platform / Application split** maps 1-to-1 onto our `rg-runtime` host (display, 6-primitive renderer, chiptune synth, `muOS-Keys` controller input) vs. individual game cartridges!
- **Pros:** Native speed + Elm-like ergonomics out of the box for Game #2, #3, etc.
- **Risks:** Roc is still pre-1.0 (syntax/tooling churn); doesn't compile existing Elm 0.19.1 code without porting.

### Path D — Native Languages with WebAssembly Dual-Targets (Go / Rust / OCaml)
- **OCaml (`ocamlopt` + `Melange`):** Closest mature ML-family alternative to Elm with a proven native ARM64 compiler AND clean browser JS output.
- **Go (`Ebitengine` or our `internal/fb` + `internal/sdl`) / Rust (`macroquad`):** Zero-friction native ARM64 binaries + WASM web builds, though less Elm-like ergonomically.

---

## 4. Integration with `config/games.toml` & Multi-Game Launcher

`config/games.toml` already includes a per-game `runtime` field (`runtime = "elm-canvas-v1"`). Supporting native games alongside Elm/V8 games only requires adding new runtime types in `internal/config` and `internal/builder`:

```toml
[[games]]
id = "mount-diablo"
title = "Mount Diablo"
repo = "https://github.com/aren55555/diablo-game.git"
ref = "main"
runtime = "elm-canvas-v1"      # future: "elm-shermes-v1" or "elm-go-v1"
entrypoint = "elm.js"
enabled = true

# Example V2 native cartridge:
# [[games]]
# id = "diablo-sequel"
# title = "Mount Diablo II"
# repo = "https://github.com/aren55555/diablo-2.git"
# ref = "main"
# runtime = "native-elf"       # direct linux/arm64 ELF linked against libSDL2
# entrypoint = "game-arm64"
# enabled = true
```

---

## 5. Proposed V2 Experiment Sequence (January 2027)

1. **Spike 1 (1–2 hours) — `elm-optimize-level-2` + Render Pipelining:**
   - Measure FPS gain on real Black RG35XX Pro; establish a locked 60.0 FPS baseline.
2. **Spike 2 (1 weekend) — Static Hermes (`shermes`) Benchmark on Mount Diablo:**
   - Cross-compile `elm.js` with `shermes -O` inside the Colima `containerd` `arm64` builder.
   - Benchmark boot time, RSS memory, binary size, and `avg_elm_ms` on the Black RG35XX Pro against `bin/node` (target: `< 1s` boot, `< 6 ms/frame`, `< 15 MB` binary).
3. **Spike 3 (1 weekend) — Roc Platform Prototype for Game #2:**
   - Wire a minimal `rg35xx-platform` host for Roc exposing our 6 draw primitives + chiptune SFX/music + 4-player gamepad state.
   - Build a tiny 2-screen test game compiling to both `linux/arm64` (RG35XX Pro) and `wasm32` (browser) to evaluate ergonomics vs. Elm.
4. **Decision Gate:**
   - If `shermes` hits `< 6 ms/frame` on Cortex-A53 → adopt **Path A** for all Elm games and retire `bin/node`.
   - If `shermes` is still > 12 ms/frame → decide between **Path B** (typed Elm→Go transpiler for Mount Diablo) and **Path C** (Roc platform for new games).
