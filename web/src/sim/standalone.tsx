/**
 * Standalone, reusable RG35XX Pro Browser Simulator bundle.
 *
 * Usage on any webpage:
 *   <script type="module" src="https://games.gaymboiii.com/sim/rg35xx-pro-sim.js"></script>
 *   <rg35xx-pro-sim src="/cartridges/mount-diablo.gbcart.tar.gz" title="Mount Diablo" theme="purple"></rg35xx-pro-sim>
 *
 * Or programmatically:
 *   import { mountRG35XXProSim } from "https://games.gaymboiii.com/sim/rg35xx-pro-sim.js";
 *   const dispose = mountRG35XXProSim(el, { title: "Times Table", urls: ["times-table.gbcart.tar.gz"] });
 */
import { render } from "@solidjs/web";
import consoleCSS from "../ui/console.css?inline";
import simCSS from "./sim.css?inline";
import { applyThemeToDocument } from "../ui/theme";
import { RG35XXProSim, type RG35XXProSimProps } from "./RG35XXProSim";

export { RG35XXProSim, type RG35XXProSimProps };
export { loadCartridgeFromUrls, unpackCartridgeArchive } from "./cartridge";
export { BrowserElmHost } from "./elmHost";
export { PixelRenderer } from "./renderer";
export { WebChiptuneSynth } from "./audio";

let stylesInjected = false;

function ensureStandaloneStyles() {
  if (stylesInjected || typeof document === "undefined") return;
  stylesInjected = true;
  const style = document.createElement("style");
  style.setAttribute("data-rg35xx-pro-sim", "1");
  style.textContent = `${consoleCSS}\n${simCSS}`;
  document.head.appendChild(style);
}

/** Mounts a reusable RG35XX Pro handheld simulator into target element and returns a dispose function. */
export function mountRG35XXProSim(target: HTMLElement, props: RG35XXProSimProps): () => void {
  ensureStandaloneStyles();
  if (props.theme) {
    applyThemeToDocument(props.theme);
  }
  return render(() => <RG35XXProSim {...props} />, target);
}

class RG35XXProSimElement extends HTMLElement {
  private dispose: (() => void) | null = null;

  static get observedAttributes() {
    return ["src", "title", "cover", "theme", "cartridge-id"];
  }

  connectedCallback() {
    this.mount();
  }

  attributeChangedCallback() {
    if (this.isConnected) this.mount();
  }

  disconnectedCallback() {
    this.dispose?.();
    this.dispose = null;
  }

  private mount() {
    this.dispose?.();
    this.dispose = null;
    this.innerHTML = "";
    const src = (this.getAttribute("src") || "").trim();
    if (!src) return;
    const urls = src
      .split(",")
      .map((s) => s.trim())
      .filter(Boolean);
    this.dispose = mountRG35XXProSim(this, {
      cartridgeId: this.getAttribute("cartridge-id") || undefined,
      title: this.getAttribute("title") || "GAYMBOIII Cartridge",
      coverUrl: this.getAttribute("cover") || undefined,
      theme: this.getAttribute("theme") || "purple",
      urls,
    });
  }
}

if (typeof customElements !== "undefined" && !customElements.get("rg35xx-pro-sim")) {
  customElements.define("rg35xx-pro-sim", RG35XXProSimElement);
}
