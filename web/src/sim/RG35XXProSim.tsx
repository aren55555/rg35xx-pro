import { createEffect, createSignal } from "solid-js";
import { Show } from "@solidjs/web";
import { TbOutlineRefresh, TbOutlineVolume, TbOutlineVolumeOff } from "solid-icons/tb";
import { findTheme } from "../ui/theme";
import { WebChiptuneSynth } from "./audio";
import { loadCartridgeFromUrls, type LoadedCartridge } from "./cartridge";
import { BrowserElmHost, emptyPad, type PadState } from "./elmHost";
import { BrowserWasmHost, type CanvasGameHost } from "./wasmHost";
import { LOGICAL_HEIGHT, LOGICAL_WIDTH, PixelRenderer } from "./renderer";
import "./sim.css";

export interface RG35XXProSimProps {
  /** Cartridge slug ID (used for legacy 5-button compatibility like mount-diablo). */
  cartridgeId?: string;
  /** Display title shown on the load-in splash screen and bezel. */
  title: string;
  /** Ordered candidate URLs (.gbcart.tar.gz or elm.js) to fetch and boot. */
  urls: string[];
  /** Optional cover art URL shown during cartridge boot splash. */
  coverUrl?: string;
  /** Active GAYMBOIII theme key (e.g. COLOR_THEME_PURPLE or "purple"). */
  theme?: string;
  /** Optional callback when the user presses the physical M button or requests exit. */
  onExit?: () => void;
}

type PadButton = keyof PadState;

const KEY_TO_BUTTON: Record<string, PadButton> = {
  ArrowLeft: "left",
  KeyA: "left",
  ArrowRight: "right",
  KeyD: "right",
  ArrowUp: "up",
  KeyW: "up",
  ArrowDown: "down",
  KeyS: "down",
  KeyZ: "a",
  KeyK: "a",
  Space: "a",
  KeyX: "b",
  KeyJ: "b",
  KeyC: "x",
  KeyI: "x",
  KeyV: "y",
  KeyU: "y",
  KeyQ: "l",
  KeyE: "r",
  Enter: "start",
  Tab: "select",
  ShiftRight: "select",
};

const PREVENT_DEFAULT_KEYS = new Set(Object.keys(KEY_TO_BUTTON));

/**
 * Reusable RG35XX Pro Browser Simulator component.
 * Loads any elm-canvas-v1 .gbcart.tar.gz (or elm.js), displays the GAYMBOIII OS
 * load-in artwork splash, renders 384x240 pixel graphics at 60 FPS, synthesizes
 * chiptune + SynthLab audio via Web Audio API, and accepts touch, keyboard, and Gamepad input.
 */
export function RG35XXProSim(props: RG35XXProSimProps) {
  let canvasEl: HTMLCanvasElement | undefined;
  let renderer: PixelRenderer | null = null;
  let host: CanvasGameHost | null = null;
  let synth: WebChiptuneSynth | null = null;
  let rafId = 0;
  let loadedCart: LoadedCartridge | null = null;
  let coverBlobUrl: string | undefined;
  let loadSeq = 0;

  const keyButtons = new Set<PadButton>();
  const pointerButtons = new Map<number, PadButton>();

  const [status, setStatus] = createSignal<"loading" | "running" | "error">("loading");
  const [errorMsg, setErrorMsg] = createSignal("");
  const [muted, setMuted] = createSignal(false);
  const [audioLocked, setAudioLocked] = createSignal(true);
  const [gamepadName, setGamepadName] = createSignal("");
  const [pressedMask, setPressedMask] = createSignal<Record<string, boolean>>({});
  const [fps, setFps] = createSignal(60);

  function computePad(): PadState {
    const pad = emptyPad();
    for (const b of keyButtons) pad[b] = true;
    for (const b of pointerButtons.values()) pad[b] = true;

    // Poll HTML5 Gamepad API if any USB/Bluetooth controller is connected
    if (typeof navigator !== "undefined" && typeof navigator.getGamepads === "function") {
      const gps = navigator.getGamepads();
      let activeName = "";
      for (let i = 0; i < gps.length; i++) {
        const gp = gps[i];
        if (!gp || !gp.connected) continue;
        activeName = gp.id;
        const btn = (idx: number) => Boolean(gp.buttons[idx]?.pressed);
        const ax0 = gp.axes[0] ?? 0;
        const ax1 = gp.axes[1] ?? 0;
        if (btn(14) || ax0 < -0.4) pad.left = true;
        if (btn(15) || ax0 > 0.4) pad.right = true;
        if (btn(12) || ax1 < -0.4) pad.up = true;
        if (btn(13) || ax1 > 0.4) pad.down = true;
        if (btn(0)) pad.b = true;
        if (btn(1)) pad.a = true;
        if (btn(2)) pad.y = true;
        if (btn(3)) pad.x = true;
        if (btn(4)) pad.l = true;
        if (btn(5)) pad.r = true;
        if (btn(8)) pad.select = true;
        if (btn(9)) pad.start = true;
        break;
      }
      if (activeName !== gamepadName()) {
        setGamepadName(activeName);
      }
    }
    return pad;
  }

  function syncPressedVisuals() {
    const next: Record<string, boolean> = {};
    for (const b of keyButtons) next[b] = true;
    for (const b of pointerButtons.values()) next[b] = true;
    setPressedMask(next);
  }

  function unlockAudio() {
    if (!synth) return;
    synth.unlock();
    setAudioLocked(!synth.isUnlocked());
  }

  function toggleMute() {
    if (!synth) return;
    unlockAudio();
    const next = !muted();
    setMuted(next);
    synth.setUserMuted(next);
  }

  function stopLoop() {
    if (rafId) {
      window.cancelAnimationFrame(rafId);
      rafId = 0;
    }
    host?.dispose();
    host = null;
    synth?.reset();
  }

  async function startHostFromLoaded(cart: LoadedCartridge, mySeq?: number) {
    stopLoop();
    if (!renderer || !synth) return;

    renderer.clearSprites();
    synth.setAssetFiles(cart.files);
    const themeTok = findTheme(props.theme);
    const callbacks = {
      onSprites: (sheet: Parameters<PixelRenderer["bakeSprites"]>[0]) => renderer?.bakeSprites(sheet),
      onAudioBank: (bank: Parameters<WebChiptuneSynth["registerBank"]>[0]) => synth?.registerBank(bank),
      onMusic: (track: string) => synth?.setTrack(track),
    };

    if (cart.kind === "wasm" && cart.wasmBytes) {
      const wasmHost = await BrowserWasmHost.create(cart.wasmBytes, {
        cartridgeId: props.cartridgeId,
        theme: themeTok.id,
        callbacks,
      });
      if (mySeq !== undefined && mySeq !== loadSeq) {
        wasmHost.dispose();
        return;
      }
      host = wasmHost;
    } else if (cart.elmCode) {
      host = new BrowserElmHost(cart.elmCode, {
        cartridgeId: props.cartridgeId,
        title: props.title,
        theme: themeTok.id,
        callbacks,
      });
    } else {
      throw new Error("Cartridge has neither WASM nor Elm entrypoint.");
    }

    setStatus("running");
    setErrorMsg("");

    let prevTime = performance.now();
    let fpsFrames = 0;
    let fpsWindow = prevTime;

    const tick = (now: number) => {
      if (!host || !renderer || !synth) return;
      let dt = now - prevTime;
      prevTime = now;
      if (dt < 1 || dt > 33.3) dt = 16.666;

      const pad = computePad();
      const frame = host.step(dt, pad);
      renderer.render(frame.draws);

      synth.setGameMuted(frame.muted);
      for (let i = 0; i < frame.sfx.length; i++) {
        synth.play(frame.sfx[i]);
      }

      fpsFrames++;
      if (now - fpsWindow >= 500) {
        const measured = Math.round((fpsFrames * 1000) / (now - fpsWindow));
        if (measured > 0) setFps(measured);
        fpsFrames = 0;
        fpsWindow = now;
      }

      rafId = window.requestAnimationFrame(tick);
    };

    rafId = window.requestAnimationFrame(tick);
  }

  async function bootCartridge() {
    const mySeq = ++loadSeq;
    stopLoop();
    if (coverBlobUrl) {
      URL.revokeObjectURL(coverBlobUrl);
      coverBlobUrl = undefined;
    }
    loadedCart = null;
    setStatus("loading");
    setErrorMsg("");

    const themeKey = props.theme ?? "COLOR_THEME_PURPLE";
    let coverImg: HTMLImageElement | null = null;
    if (props.coverUrl) {
      coverImg = new Image();
      coverImg.crossOrigin = "anonymous";
      coverImg.src = props.coverUrl;
      coverImg.onload = () => {
        if (mySeq === loadSeq && status() === "loading") {
          renderer?.renderLoadingSplash(props.title, "LOADING...", themeKey, coverImg);
        }
      };
    }
    renderer?.renderLoadingSplash(props.title, "LOADING...", themeKey, coverImg);

    const splashStart = performance.now();
    try {
      const cart = await loadCartridgeFromUrls(props.urls);
      if (mySeq !== loadSeq) {
        if (cart.coverBlobUrl) URL.revokeObjectURL(cart.coverBlobUrl);
        return;
      }
      loadedCart = cart;
      coverBlobUrl = cart.coverBlobUrl;

      // Show the cartridge load-in artwork splash briefly so boot feels authentic like the handheld
      const elapsed = performance.now() - splashStart;
      const minSplashMs = 360;
      if (elapsed < minSplashMs) {
        await new Promise((r) => window.setTimeout(r, minSplashMs - elapsed));
      }
      if (mySeq !== loadSeq) return;

      await startHostFromLoaded(cart, mySeq);
    } catch (err) {
      if (mySeq !== loadSeq) return;
      setStatus("error");
      setErrorMsg(err instanceof Error ? err.message : String(err));
    }
  }

  function restartGame() {
    unlockAudio();
    if (loadedCart) {
      startHostFromLoaded(loadedCart);
    } else {
      void bootCartridge();
    }
  }

  function bindButtonPointer(btn: PadButton) {
    return {
      onPointerDown: (ev: PointerEvent) => {
        ev.preventDefault();
        unlockAudio();
        (ev.currentTarget as HTMLElement).setPointerCapture?.(ev.pointerId);
        pointerButtons.set(ev.pointerId, btn);
        syncPressedVisuals();
      },
      onPointerUp: (ev: PointerEvent) => {
        pointerButtons.delete(ev.pointerId);
        syncPressedVisuals();
      },
      onPointerCancel: (ev: PointerEvent) => {
        pointerButtons.delete(ev.pointerId);
        syncPressedVisuals();
      },
      onLostPointerCapture: (ev: PointerEvent) => {
        pointerButtons.delete(ev.pointerId);
        syncPressedVisuals();
      },
    };
  }

  createEffect(
    () => undefined,
    () => {
      if (canvasEl) {
        const ctx = canvasEl.getContext("2d", { alpha: false });
        if (ctx) {
          ctx.imageSmoothingEnabled = false;
          renderer = new PixelRenderer(ctx);
        }
      }
      synth = new WebChiptuneSynth();
      setAudioLocked(!synth.isUnlocked());

      const onKeyDown = (ev: KeyboardEvent) => {
        if (ev.metaKey || ev.ctrlKey || ev.altKey) return;
        const target = ev.target as HTMLElement | null;
        if (target && (target.tagName === "INPUT" || target.tagName === "TEXTAREA")) return;

        if (ev.code === "Escape" && props.onExit) {
          ev.preventDefault();
          props.onExit();
          return;
        }
        if (ev.code === "KeyR" && !ev.repeat) {
          ev.preventDefault();
          restartGame();
          return;
        }
        const btn = KEY_TO_BUTTON[ev.code];
        if (!btn) return;
        if (PREVENT_DEFAULT_KEYS.has(ev.code)) ev.preventDefault();
        unlockAudio();
        keyButtons.add(btn);
        syncPressedVisuals();
      };

      const onKeyUp = (ev: KeyboardEvent) => {
        const btn = KEY_TO_BUTTON[ev.code];
        if (!btn) return;
        keyButtons.delete(btn);
        syncPressedVisuals();
      };

      const onBlur = () => {
        keyButtons.clear();
        pointerButtons.clear();
        syncPressedVisuals();
      };

      window.addEventListener("keydown", onKeyDown);
      window.addEventListener("keyup", onKeyUp);
      window.addEventListener("blur", onBlur);

      return () => {
        window.removeEventListener("keydown", onKeyDown);
        window.removeEventListener("keyup", onKeyUp);
        window.removeEventListener("blur", onBlur);
        loadSeq++;
        stopLoop();
        synth?.close();
        synth = null;
        if (coverBlobUrl) {
          URL.revokeObjectURL(coverBlobUrl);
          coverBlobUrl = undefined;
        }
      };
    }
  );

  // Boot whenever cartridge URLs change
  createEffect(
    () => `${props.cartridgeId ?? ""}|${props.urls.join(",")}`,
    () => {
      if (renderer && props.urls.length > 0) {
        void bootCartridge();
      }
    }
  );

  const isPressed = (b: PadButton) => Boolean(pressedMask()[b]);

  return (
    <div class="gb-sim-stage">
      <div class="gb-sim-device" role="application" aria-label={`RG35XX Pro Simulator — ${props.title}`}>
        <div class="gb-sim-topbar">
          <div class="gb-sim-led-group gb-pixel">
            <span class={`gb-sim-led ${status()}`} />
            <span>{status() === "running" ? "LIVE" : status() === "loading" ? "BOOT" : "ERR"}</span>
          </div>
          <div class="gb-sim-model gb-pixel">RG35XX PRO</div>
          <div class="gb-sim-hw-actions">
            <button
              type="button"
              class={`gb-sim-mini-btn gb-pixel${muted() ? "" : " active"}`}
              onClick={toggleMute}
              title={muted() ? "Unmute Audio" : "Mute Audio"}
              aria-label={muted() ? "Unmute Audio" : "Mute Audio"}
            >
              <Show when={muted()} fallback={<TbOutlineVolume size={14} />}>
                <TbOutlineVolumeOff size={14} />
              </Show>
            </button>
            <button
              type="button"
              class="gb-sim-mini-btn gb-pixel"
              onClick={restartGame}
              title="Restart Cartridge (R)"
              aria-label="Restart Cartridge"
            >
              <TbOutlineRefresh size={14} />
            </button>
          </div>
        </div>

        {/* 3.5" 4:3 IPS Screen Bezel */}
        <div class="gb-sim-bezel">
          <div class="gb-sim-viewport" onClick={unlockAudio}>
            <canvas
              ref={canvasEl}
              class="gb-sim-canvas"
              width={LOGICAL_WIDTH}
              height={LOGICAL_HEIGHT}
            />
            <div class="gb-sim-sheen" />

            <Show when={status() === "running" && audioLocked() && !muted()}>
              <button
                type="button"
                class="gb-sim-audio-pill"
                onClick={(e) => {
                  e.stopPropagation();
                  unlockAudio();
                }}
              >
                <TbOutlineVolume size={14} />
                <span>Tap or press any key for sound</span>
              </button>
            </Show>

            <Show when={status() === "error"}>
              <div class="gb-sim-overlay">
                <div class="gb-pixel" style={{ color: "#ffb8c6", "font-size": "0.84rem" }}>
                  COULD NOT BOOT CARTRIDGE
                </div>
                <div style={{ "font-size": "0.76rem", color: "var(--text-sec)" }}>{errorMsg()}</div>
                <button type="button" class="gb-btn primary sm" onClick={() => void bootCartridge()}>
                  Try Again
                </button>
              </div>
            </Show>
          </div>
          <div class="gb-sim-bezel-foot gb-pixel">
            <span>GAYMBOIII · 384×240</span>
            <span>{status() === "running" ? `${fps()} FPS` : "LOADING"}</span>
          </div>
        </div>

        {/* Shoulder Triggers */}
        <div class="gb-sim-shoulders">
          <button
            type="button"
            class={`gb-sim-shoulder-btn gb-pixel${isPressed("l") ? " pressed" : ""}`}
            {...bindButtonPointer("l")}
          >
            L1
          </button>
          <button
            type="button"
            class={`gb-sim-shoulder-btn gb-pixel${isPressed("r") ? " pressed" : ""}`}
            {...bindButtonPointer("r")}
          >
            R1
          </button>
        </div>

        {/* Main Control Deck */}
        <div class="gb-sim-deck">
          <div class="gb-sim-dpad" aria-label="D-Pad">
            <button
              type="button"
              class={`gb-sim-dpad-arm gb-sim-dpad-up${isPressed("up") ? " pressed" : ""}`}
              aria-label="Up"
              {...bindButtonPointer("up")}
            >
              ▲
            </button>
            <button
              type="button"
              class={`gb-sim-dpad-arm gb-sim-dpad-down${isPressed("down") ? " pressed" : ""}`}
              aria-label="Down"
              {...bindButtonPointer("down")}
            >
              ▼
            </button>
            <button
              type="button"
              class={`gb-sim-dpad-arm gb-sim-dpad-left${isPressed("left") ? " pressed" : ""}`}
              aria-label="Left"
              {...bindButtonPointer("left")}
            >
              ◀
            </button>
            <button
              type="button"
              class={`gb-sim-dpad-arm gb-sim-dpad-right${isPressed("right") ? " pressed" : ""}`}
              aria-label="Right"
              {...bindButtonPointer("right")}
            >
              ▶
            </button>
            <div class="gb-sim-dpad-center" aria-hidden="true" />
          </div>

          <div class="gb-sim-center-col">
            <button
              type="button"
              class="gb-sim-menu-btn gb-pixel"
              onClick={props.onExit ?? restartGame}
              title={props.onExit ? "Back to Game Library (Esc)" : "Restart Cartridge (R)"}
            >
              M
            </button>
            <span class="gb-sim-caption gb-pixel">{props.onExit ? "MENU" : "RST"}</span>
          </div>

          <div class="gb-sim-abxy" aria-label="Face Buttons">
            <button
              type="button"
              class={`gb-sim-face-btn gb-sim-btn-x gb-pixel${isPressed("x") ? " pressed" : ""}`}
              {...bindButtonPointer("x")}
            >
              X
            </button>
            <button
              type="button"
              class={`gb-sim-face-btn gb-sim-btn-y gb-pixel${isPressed("y") ? " pressed" : ""}`}
              {...bindButtonPointer("y")}
            >
              Y
            </button>
            <button
              type="button"
              class={`gb-sim-face-btn gb-sim-btn-a gb-pixel${isPressed("a") ? " pressed" : ""}`}
              {...bindButtonPointer("a")}
            >
              A
            </button>
            <button
              type="button"
              class={`gb-sim-face-btn gb-sim-btn-b gb-pixel${isPressed("b") ? " pressed" : ""}`}
              {...bindButtonPointer("b")}
            >
              B
            </button>
          </div>
        </div>

        {/* Bottom SELECT / Speaker / START */}
        <div class="gb-sim-bottom-row">
          <div class="gb-sim-pill-col">
            <button
              type="button"
              class={`gb-sim-pill-btn${isPressed("select") ? " pressed" : ""}`}
              aria-label="Select"
              {...bindButtonPointer("select")}
            />
            <span class="gb-sim-caption gb-pixel">SELECT</span>
          </div>

          <div class="gb-sim-speaker" aria-hidden="true">
            <span /><span /><span /><span /><span />
            <span /><span /><span /><span /><span />
            <span /><span /><span /><span /><span />
          </div>

          <div class="gb-sim-pill-col">
            <button
              type="button"
              class={`gb-sim-pill-btn${isPressed("start") ? " pressed" : ""}`}
              aria-label="Start"
              {...bindButtonPointer("start")}
            />
            <span class="gb-sim-caption gb-pixel">START</span>
          </div>
        </div>
      </div>

      <div class="gb-sim-legend">
        <span><kbd>WASD</kbd>/<kbd>Arrows</kbd> Move</span>
        <span><kbd>Z</kbd>/<kbd>Space</kbd> A</span>
        <span><kbd>X</kbd> B</span>
        <span><kbd>C</kbd>/<kbd>V</kbd> X/Y</span>
        <span><kbd>Q</kbd>/<kbd>E</kbd> L1/R1</span>
        <span><kbd>Enter</kbd> Start</span>
        <span><kbd>R</kbd> Restart</span>
        <Show when={gamepadName()}>
          <span class="gb-sim-gp-badge gb-pixel connected">GAMEPAD OK</span>
        </Show>
      </div>
    </div>
  );
}
