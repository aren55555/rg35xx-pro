import type { AudioBank } from "./audio";
import type { ElmFrame, ElmHostCallbacks, PadState } from "./elmHost";
import { decodeAudioBankPB, decodeSpriteSheetPB } from "./pb";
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

const MAX_SAVE_STATE_BYTES = 64 * 1024;
const SAVE_FLUSH_INTERVAL_MS = 1000;

/**
 * Pure-browser sandboxed wasm-canvas-v1 runtime host (mirrors internal/wasmhost/host.go).
 * Exposes ONLY the minimal "gb" canvas, audio & sandboxed save-slot imports to the WebAssembly guest.
 */
export class BrowserWasmHost implements CanvasGameHost {
  private memory: WebAssembly.Memory | null = null;
  private fnStep: ((...args: number[]) => void) | null = null;
  private stepArity = 4;
  private draws: RawDrawCmd[] = [];
  private sfx: string[] = [];
  private disposed = false;
  private saveStorageKey: string | null = null;
  private savedBytes: Uint8Array = new Uint8Array(0);
  private savedStr = "";
  private saveDirty = false;
  private lastFlushMs = 0;

  private constructor() {}

  static async create(
    wasmBytes: Uint8Array,
    opts: {
      cartridgeId?: string;
      theme?: string;
      seed?: number;
      epochMs?: number;
      callbacks?: ElmHostCallbacks;
    }
  ): Promise<BrowserWasmHost> {
    const host = new BrowserWasmHost();
    const decoder = new TextDecoder("utf-8");
    const encoder = new TextEncoder();

    if (opts.cartridgeId) {
      host.saveStorageKey = `gaymboiii:save:${opts.cartridgeId}`;
      try {
        const stored = globalThis.localStorage?.getItem(host.saveStorageKey);
        if (stored) {
          let bytes = encoder.encode(stored);
          if (bytes.byteLength > MAX_SAVE_STATE_BYTES) {
            bytes = bytes.slice(0, MAX_SAVE_STATE_BYTES);
          }
          host.savedBytes = bytes;
          host.savedStr = decoder.decode(bytes);
        }
      } catch {
        // Ignore storage restrictions (e.g. private browsing / iframe sandbox)
      }
    }

    const readBytes = (ptr: number, len: number): Uint8Array => {
      if (!host.memory || len <= 0) return new Uint8Array(0);
      return new Uint8Array(host.memory.buffer, ptr >>> 0, len >>> 0);
    };

    const readStr = (ptr: number, len: number): string => {
      if (!host.memory || len <= 0) return "";
      return decoder.decode(readBytes(ptr, len));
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
          const cue = readStr(ptr, len);
          if (!cue) return;
          if (cue.startsWith("rumble:")) {
            const ms = Number.parseInt(cue.slice(7), 10);
            if (Number.isFinite(ms) && ms > 0 && typeof navigator !== "undefined" && typeof navigator.vibrate === "function") {
              navigator.vibrate(Math.min(350, Math.max(25, ms)));
            }
            return;
          }
          host.sfx.push(cue);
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
        register_sprites_pb(ptr: number, len: number) {
          const raw = readBytes(ptr, len);
          if (raw.byteLength === 0) return;
          opts.callbacks?.onSprites?.(decodeSpriteSheetPB(raw));
        },
        register_audio_json(ptr: number, len: number) {
          const raw = readStr(ptr, len);
          if (!raw) return;
          const bank = JSON.parse(raw) as AudioBank;
          opts.callbacks?.onAudioBank?.(bank);
        },
        register_audio_pb(ptr: number, len: number) {
          const raw = readBytes(ptr, len);
          if (raw.byteLength === 0) return;
          opts.callbacks?.onAudioBank?.(decodeAudioBankPB(raw));
        },
        epoch_ms(): bigint {
          return BigInt(Math.trunc(opts.epochMs ?? Date.now()));
        },
        load_state(dstPtr: number, maxLen: number): number {
          const n = host.savedBytes.byteLength;
          if (n === 0) return 0;
          if (dstPtr === 0 && maxLen === 0) return n;
          if (!host.memory || maxLen <= 0) return 0;
          const count = Math.min(n, maxLen >>> 0);
          const dst = new Uint8Array(host.memory.buffer, dstPtr >>> 0, count);
          dst.set(host.savedBytes.subarray(0, count));
          return count;
        },
        save_state(ptr: number, len: number) {
          const n = len >>> 0;
          if (n === 0 || n > MAX_SAVE_STATE_BYTES) return;
          const next = readStr(ptr, n);
          if (!next || next === host.savedStr) return;
          host.savedStr = next;
          host.savedBytes = encoder.encode(next);
          host.saveDirty = true;
          const now = Date.now();
          if (host.lastFlushMs === 0 || now - host.lastFlushMs >= SAVE_FLUSH_INTERVAL_MS) {
            host.flushSave();
          }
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

  flushSave() {
    if (!this.saveDirty || !this.saveStorageKey) return;
    try {
      globalThis.localStorage?.setItem(this.saveStorageKey, this.savedStr);
      this.saveDirty = false;
      this.lastFlushMs = Date.now();
    } catch {
      // Ignore quota / storage errors
    }
  }

  dispose() {
    this.flushSave();
    this.disposed = true;
    this.fnStep = null;
    this.memory = null;
  }
}
