import type { AudioBank } from "./audio";
import type { ElmFrame, ElmHostCallbacks, PadState } from "./elmHost";
import type { RawDrawCmd, RawSpriteSheet } from "./renderer";

export interface CanvasGameHost {
  step(dtMs: number, pad: PadState): ElmFrame;
  dispose(): void;
}

function themeIdFromSlug(theme?: string): number {
  switch ((theme || "").toLowerCase().trim()) {
    case "ruby":
      return 1;
    case "teal":
      return 2;
    case "stealth":
      return 3;
    case "forest":
      return 4;
    default:
      return 0;
  }
}

function rgbaToHex(rgba: number): string {
  const u = rgba >>> 0;
  const r = ((u >>> 24) & 0xff).toString(16).padStart(2, "0");
  const g = ((u >>> 16) & 0xff).toString(16).padStart(2, "0");
  const b = ((u >>> 8) & 0xff).toString(16).padStart(2, "0");
  return `#${r}${g}${b}`;
}

function padMask(p: PadState): number {
  let m = 0;
  if (p.left) m |= 1;
  if (p.right) m |= 2;
  if (p.up) m |= 4;
  if (p.down) m |= 8;
  if (p.start) m |= 16;
  if (p.a) m |= 32;
  if (p.b) m |= 64;
  if (p.x) m |= 128;
  if (p.y) m |= 256;
  if (p.l) m |= 512;
  if (p.r) m |= 1024;
  if (p.select) m |= 2048;
  return m;
}

/**
 * Pure-browser sandboxed wasm-canvas-v1 runtime host (mirrors internal/wasmhost/host.go).
 * Exposes ONLY the minimal "gb" canvas & audio imports to the WebAssembly guest.
 */
export class BrowserWasmHost implements CanvasGameHost {
  private memory: WebAssembly.Memory | null = null;
  private fnStep: ((...args: number[]) => void) | null = null;
  private stepArity = 4;
  private draws: RawDrawCmd[] = [];
  private sfx: string[] = [];
  private disposed = false;

  private constructor() {}

  static async create(
    wasmBytes: Uint8Array,
    opts: {
      theme?: string;
      seed?: number;
      epochMs?: number;
      callbacks?: ElmHostCallbacks;
    }
  ): Promise<BrowserWasmHost> {
    const host = new BrowserWasmHost();
    const decoder = new TextDecoder("utf-8");

    const readStr = (ptr: number, len: number): string => {
      if (!host.memory || len <= 0) return "";
      const view = new Uint8Array(host.memory.buffer, ptr >>> 0, len >>> 0);
      return decoder.decode(view);
    };

    const imports: WebAssembly.Imports = {
      gb: {
        draw_rect(x: number, y: number, w: number, h: number, rgba: number) {
          host.draws.push(["r", x, y, w, h, rgbaToHex(rgba)]);
        },
        draw_circle(x: number, y: number, r: number, rgba: number, filled: number) {
          host.draws.push(["c", x, y, r, rgbaToHex(rgba), filled !== 0]);
        },
        draw_line(x1: number, y1: number, x2: number, y2: number, thickness: number, rgba: number) {
          host.draws.push(["l", x1, y1, x2, y2, thickness, rgbaToHex(rgba)]);
        },
        draw_text(ptr: number, len: number, x: number, y: number, rgba: number, align: number, scale: number) {
          host.draws.push(["t", readStr(ptr, len), x, y, rgbaToHex(rgba), align, scale]);
        },
        draw_sprite(
          ptr: number,
          len: number,
          x: number,
          y: number,
          anchor: number,
          flip: number,
          flash: number,
          scale: number
        ) {
          host.draws.push(["s", readStr(ptr, len), x, y, anchor, flip !== 0, flash !== 0, scale]);
        },
        set_alpha(a: number) {
          host.draws.push(["a", a]);
        },
        play_sfx(ptr: number, len: number) {
          host.sfx.push(readStr(ptr, len));
        },
        set_music(ptr: number, len: number) {
          const track = readStr(ptr, len);
          if (track) opts.callbacks?.onMusic?.(track);
        },
        register_sprites_json(ptr: number, len: number) {
          const raw = readStr(ptr, len);
          if (!raw) return;
          const sheet = JSON.parse(raw) as RawSpriteSheet;
          opts.callbacks?.onSprites?.(sheet);
        },
        register_audio_json(ptr: number, len: number) {
          const raw = readStr(ptr, len);
          if (!raw) return;
          const bank = JSON.parse(raw) as AudioBank;
          opts.callbacks?.onAudioBank?.(bank);
        },
        epoch_ms(): bigint {
          return BigInt(Math.trunc(opts.epochMs ?? Date.now()));
        },
        panic(ptr: number, len: number) {
          throw new Error(`WASM cartridge panic: ${readStr(ptr, len)}`);
        },
        dbg(_ptr: number, _len: number) {
          // Ignored in browser release mode
        },
      },
    };

    const copy = new Uint8Array(wasmBytes.byteLength);
    copy.set(wasmBytes);
    const { instance } = await WebAssembly.instantiate(copy, imports);
    const exports = instance.exports as Record<string, unknown>;

    if (!(exports.memory instanceof WebAssembly.Memory)) {
      throw new Error("WASM cartridge does not export linear memory.");
    }
    const fnInit = exports.gb_init;
    const fnStep = exports.gb_step;
    if (typeof fnInit !== "function" || typeof fnStep !== "function") {
      throw new Error("WASM cartridge is missing required gb_init / gb_step exports.");
    }

    host.memory = exports.memory;
    host.fnStep = fnStep as (...args: number[]) => void;
    host.stepArity = fnStep.length;

    const seed = (opts.seed ?? 1 + Math.floor(Math.random() * 2147483645)) >>> 0;
    const themeId = themeIdFromSlug(opts.theme);
    if (fnInit.length >= 2) {
      (fnInit as (s: number, t: number) => void)(seed, themeId);
    } else {
      (fnInit as (s: number) => void)(seed);
    }

    return host;
  }

  step(dtMs: number, pad: PadState): ElmFrame {
    if (this.disposed || !this.fnStep) {
      return { draws: this.draws, sfx: [], muted: false };
    }
    this.draws = [];
    this.sfx = [];
    const mask = padMask(pad);
    if (this.stepArity >= 6) {
      this.fnStep(dtMs, mask, 0, 0, 0, 0);
    } else {
      this.fnStep(dtMs, mask, 0, 0);
    }
    return { draws: this.draws, sfx: this.sfx, muted: false };
  }

  dispose() {
    this.disposed = true;
    this.fnStep = null;
    this.memory = null;
  }
}
