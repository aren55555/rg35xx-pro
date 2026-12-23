import type { AudioBank } from "./audio";
import type { RawDrawCmd, RawSpriteSheet } from "./renderer";

export interface PadState {
  left: boolean;
  right: boolean;
  up: boolean;
  down: boolean;
  a: boolean;
  b: boolean;
  x: boolean;
  y: boolean;
  l: boolean;
  r: boolean;
  start: boolean;
  select: boolean;
}

export function emptyPad(): PadState {
  return {
    left: false,
    right: false,
    up: false,
    down: false,
    a: false,
    b: false,
    x: false,
    y: false,
    l: false,
    r: false,
    start: false,
    select: false,
  };
}

export interface ElmFrame {
  draws: RawDrawCmd[];
  sfx: string[];
  muted: boolean;
}

export interface ElmHostCallbacks {
  onSprites?: (sheet: RawSpriteSheet) => void;
  onAudioBank?: (bank: AudioBank) => void;
  onMusic?: (track: string) => void;
}

interface VirtualNode {
  nodeType: number;
  tagName: string;
  attributes: unknown[];
  childNodes: VirtualNode[];
  style: Record<string, string>;
  parentNode: VirtualNode | null;
  appendChild: (c: VirtualNode) => VirtualNode;
  removeChild: (c: VirtualNode) => VirtualNode;
  replaceChild: (n: VirtualNode, o: VirtualNode) => VirtualNode;
  insertBefore: (n: VirtualNode, ref: VirtualNode | null) => VirtualNode;
  setAttribute: () => void;
  removeAttribute: () => void;
  addEventListener: (type: string, fn: (ev: unknown) => void) => void;
  removeEventListener: (type: string, fn: (ev: unknown) => void) => void;
}

interface ElmPorts {
  sprites?: { subscribe: (fn: (sheet: RawSpriteSheet) => void) => void };
  audio?: { subscribe: (fn: (bank: AudioBank) => void) => void };
  frame?: { subscribe: (fn: (frame: ElmFrame) => void) => void };
  music?: { subscribe: (fn: (track: string) => void) => void };
  gamepads?: { send: (pads: PadState[]) => void };
}

/**
 * Isolated in-browser elm-canvas-v1 runtime host (mirrors internal/elmhost/host.go).
 * Evaluates compiled Elm bundles inside an isolated virtual DOM closure so multiple
 * games can boot, reset, and cleanly tear down without touching the real page DOM.
 */
export class BrowserElmHost {
  private nowMs = 0;
  private nextRafId = 1;
  private rafQueue: Array<{ id: number; cb: (ts: number) => void }> = [];
  private lastFrame: ElmFrame = { draws: [], sfx: [], muted: false };
  private ports: ElmPorts = {};
  private lastPadKey = "";
  private legacyFiveBtn: boolean;
  private disposed = false;

  constructor(
    elmCode: string,
    opts: {
      cartridgeId?: string;
      title?: string;
      theme?: string;
      seed?: number;
      titleBoss?: number;
      callbacks?: ElmHostCallbacks;
    }
  ) {
    const idLow = (opts.cartridgeId || "").toLowerCase();
    const titleLow = (opts.title || "").toLowerCase();
    this.legacyFiveBtn = idLow.includes("diablo") || titleLow.includes("diablo");

    const listeners: Record<string, Array<(ev: unknown) => void>> = Object.create(null);
    const addListener = (type: string, fn: (ev: unknown) => void) => {
      if (!listeners[type]) listeners[type] = [];
      listeners[type].push(fn);
    };
    const removeListener = (type: string, fn: (ev: unknown) => void) => {
      const list = listeners[type];
      if (!list) return;
      for (let i = list.length - 1; i >= 0; i--) {
        if (list[i] === fn) list.splice(i, 1);
      }
    };

    const makeNode = (tag?: string): VirtualNode => ({
      nodeType: 1,
      tagName: tag || "DIV",
      attributes: [],
      childNodes: [],
      style: {},
      parentNode: null,
      appendChild(c) {
        c.parentNode = this;
        this.childNodes.push(c);
        return c;
      },
      removeChild(c) {
        const i = this.childNodes.indexOf(c);
        if (i >= 0) this.childNodes.splice(i, 1);
        c.parentNode = null;
        return c;
      },
      replaceChild(n, o) {
        const i = this.childNodes.indexOf(o);
        n.parentNode = this;
        if (i >= 0) this.childNodes[i] = n;
        else this.childNodes.push(n);
        return o;
      },
      insertBefore(n, ref) {
        n.parentNode = this;
        const i = ref ? this.childNodes.indexOf(ref) : -1;
        if (i >= 0) this.childNodes.splice(i, 0, n);
        else this.childNodes.push(n);
        return n;
      },
      setAttribute() {},
      removeAttribute() {},
      addEventListener: addListener,
      removeEventListener: removeListener,
    });

    const fakeDoc = {
      hidden: false,
      visibilityState: "visible",
      body: makeNode("BODY"),
      documentElement: makeNode("HTML"),
      createTextNode(text: unknown) {
        return {
          nodeType: 3,
          data: String(text),
          replaceData(_o: number, _l: number, s: string) {
            this.data = s;
          },
        };
      },
      createElement: makeNode,
      createElementNS(_ns: string, tag: string) {
        return makeNode(tag);
      },
      createDocumentFragment() {
        return makeNode("#fragment");
      },
      addEventListener: addListener,
      removeEventListener: removeListener,
    };

    const raf = (cb: (ts: number) => void): number => {
      const id = this.nextRafId++;
      this.rafQueue.push({ id, cb });
      return id;
    };
    const caf = (id: number) => {
      for (let i = this.rafQueue.length - 1; i >= 0; i--) {
        if (this.rafQueue[i].id === id) this.rafQueue.splice(i, 1);
      }
    };

    const selfRef = this;
    const fakePerf = { now: () => selfRef.nowMs };
    const RealDate = Date;
    const FakeDate = Object.assign(
      function (...args: unknown[]) {
        if (args.length === 0) return new RealDate(Math.floor(selfRef.nowMs));
        return new (RealDate as unknown as new (...a: unknown[]) => Date)(...args);
      },
      { now: () => Math.floor(selfRef.nowMs), parse: RealDate.parse, UTC: RealDate.UTC }
    );

    const scope: Record<string, unknown> = {
      document: fakeDoc,
      navigator: { userAgent: "rg35xx-pro-web-sim" },
      location: { href: "http://rg35xx.local/", search: "", pathname: "/", hash: "" },
      performance: fakePerf,
      Date: FakeDate,
      requestAnimationFrame: raf,
      cancelAnimationFrame: caf,
      setTimeout: (cb: () => void) => raf(cb),
      clearTimeout: caf,
      addEventListener: addListener,
      removeEventListener: removeListener,
    };
    scope.window = scope;
    scope.self = scope;

    // Evaluate Elm compiled bundle against isolated scope (`(function(scope){...}(this))`).
    const evaluator = new Function(
      "window",
      "self",
      "document",
      "requestAnimationFrame",
      "cancelAnimationFrame",
      "setTimeout",
      "clearTimeout",
      "performance",
      "Date",
      "navigator",
      "location",
      "addEventListener",
      "removeEventListener",
      elmCode
    );
    evaluator.call(
      scope,
      scope,
      scope,
      fakeDoc,
      raf,
      caf,
      scope.setTimeout,
      caf,
      fakePerf,
      FakeDate,
      scope.navigator,
      scope.location,
      addListener,
      removeListener
    );

    const elmGlobal = scope.Elm as { Main?: { init?: (cfg: unknown) => { ports?: ElmPorts } } } | undefined;
    if (!elmGlobal?.Main?.init) {
      throw new Error("Elm.Main.init was not found in this cartridge bundle.");
    }

    const parent = makeNode("DIV");
    const mount = makeNode("DIV");
    parent.appendChild(mount);

    const flags = {
      debug: false,
      titleBoss: opts.titleBoss ?? 1 + Math.floor(Math.random() * 11),
      seed: opts.seed ?? 1 + Math.floor(Math.random() * 2147483645),
      theme: opts.theme ?? "purple",
    };

    const app = elmGlobal.Main.init({ node: mount, flags });
    this.ports = app.ports ?? {};

    this.ports.sprites?.subscribe((sheet) => {
      opts.callbacks?.onSprites?.(sheet);
    });
    this.ports.audio?.subscribe((bank) => {
      opts.callbacks?.onAudioBank?.(bank);
    });
    this.ports.music?.subscribe((track) => {
      opts.callbacks?.onMusic?.(String(track));
    });
    this.ports.frame?.subscribe((frame) => {
      if (frame && Array.isArray(frame.draws)) {
        this.lastFrame = {
          draws: frame.draws,
          sfx: Array.isArray(frame.sfx) ? frame.sfx : [],
          muted: Boolean(frame.muted),
        };
      }
    });

    // Flush startup commands (initial sprites, audio bank, music).
    this.stepRaf(0);
  }

  step(dtMs: number, rawPad: PadState): ElmFrame {
    if (this.disposed) return this.lastFrame;

    // Mirror cmd/runtime/main.go legacy 5-button mapping for Mount Diablo
    const pad: PadState = this.legacyFiveBtn
      ? {
          ...rawPad,
          up: rawPad.up || rawPad.a,
          down: rawPad.down || rawPad.b || rawPad.x || rawPad.y,
        }
      : rawPad;

    const key =
      (pad.left ? "1" : "0") +
      (pad.right ? "1" : "0") +
      (pad.up ? "1" : "0") +
      (pad.down ? "1" : "0") +
      (pad.a ? "1" : "0") +
      (pad.b ? "1" : "0") +
      (pad.x ? "1" : "0") +
      (pad.y ? "1" : "0") +
      (pad.l ? "1" : "0") +
      (pad.r ? "1" : "0") +
      (pad.start ? "1" : "0") +
      (pad.select ? "1" : "0");

    if (key !== this.lastPadKey && this.ports.gamepads) {
      this.lastPadKey = key;
      this.ports.gamepads.send([pad, emptyPad(), emptyPad(), emptyPad()]);
    }

    // Clear one-shot SFX before stepping the frame so stale SFX never replay
    this.lastFrame = { draws: this.lastFrame.draws, sfx: [], muted: this.lastFrame.muted };
    this.stepRaf(dtMs);
    return this.lastFrame;
  }

  private stepRaf(dtMs: number) {
    this.nowMs += dtMs;
    const batch = this.rafQueue;
    this.rafQueue = [];
    for (let i = 0; i < batch.length; i++) {
      batch[i].cb(this.nowMs);
    }
  }

  dispose() {
    this.disposed = true;
    this.rafQueue = [];
  }
}
