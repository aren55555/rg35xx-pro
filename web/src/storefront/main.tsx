import { createEffect, createMemo, createSignal } from "solid-js";
import { Errored, For, Loading, Show, render } from "@solidjs/web";
import {
  TbOutlineArrowLeft,
  TbOutlineCopy,
  TbOutlineDownload,
  TbOutlinePlayerPlay,
  TbOutlineRss,
} from "solid-icons/tb";
import "../ui/console.css";
import "./storefront.css";
import { applyThemeToDocument } from "../ui/theme";
import { ConsoleShell } from "../ui/ConsoleShell";
import { OSPanel } from "../ui/OSPanel";
import { PhysicalCartridge } from "../ui/CartridgeCard";
import { ColorSwatchPicker } from "../ui/Controls";
import { RG35XXProSim } from "../sim/RG35XXProSim";
import { fetchRSSFeed, type RSSCartridgeItem } from "./rss";

function formatCategoryLabel(raw: string): string {
  const low = raw.toLowerCase();
  if (low === "educational") return "Learning";
  return low.charAt(0).toUpperCase() + low.slice(1);
}

function parsePlayHash(): string {
  if (typeof window === "undefined") return "";
  const h = window.location.hash || "";
  const m = h.match(/^#play\/([a-z0-9][a-z0-9-]*)$/i);
  return m ? m[1].toLowerCase() : "";
}

function StorefrontApp() {
  const savedTheme =
    (typeof localStorage !== "undefined" && localStorage.getItem("gb-storefront-theme")) ||
    "COLOR_THEME_PURPLE";
  const [theme, setTheme] = createSignal(savedTheme);
  const [catFilter, setCatFilter] = createSignal("all");
  const [toast, setToast] = createSignal("");
  const [activeGameId, setActiveGameId] = createSignal(parsePlayHash());

  applyThemeToDocument(savedTheme);
  createEffect(
    () => theme(),
    (t) => {
      applyThemeToDocument(t);
      try {
        localStorage.setItem("gb-storefront-theme", t);
      } catch {
        // ignore private browsing quota errors
      }
    }
  );

  createEffect(
    () => undefined,
    () => {
      const onHashChange = () => {
        setActiveGameId(parsePlayHash());
      };
      window.addEventListener("hashchange", onHashChange);
      window.addEventListener("popstate", onHashChange);
      return () => {
        window.removeEventListener("hashchange", onHashChange);
        window.removeEventListener("popstate", onHashChange);
      };
    }
  );

  function launchGame(item: RSSCartridgeItem) {
    setActiveGameId(item.id);
    if (typeof window !== "undefined") {
      const nextHash = `#play/${item.id}`;
      if (window.location.hash !== nextHash) {
        window.history.pushState(null, "", nextHash);
      }
      window.scrollTo({ top: 0, behavior: "smooth" });
    }
  }

  function backToList() {
    setActiveGameId("");
    if (typeof window !== "undefined") {
      if (window.location.hash.startsWith("#play/")) {
        window.history.pushState(null, "", window.location.pathname + window.location.search);
      }
      window.scrollTo({ top: 0, behavior: "instant" });
    }
  }

  // Solid 2.0 native async memo: automatically integrates with <Loading> and <Errored>.
  const feed = createMemo(() => fetchRSSFeed("feed.xml"));

  const absoluteFeedUrl = () => {
    try {
      return new URL("feed.xml", window.location.href).toString();
    } catch {
      return "feed.xml";
    }
  };

  const absoluteSimUrl = () => {
    try {
      return new URL("sim/rg35xx-pro-sim.js", window.location.href).toString();
    } catch {
      return "sim/rg35xx-pro-sim.js";
    }
  };

  let toastTimer: number | undefined;
  function showToast(msg: string) {
    setToast(msg);
    if (toastTimer !== undefined) window.clearTimeout(toastTimer);
    toastTimer = window.setTimeout(() => setToast(""), 2800);
  }

  async function copyText(text: string, label: string) {
    try {
      await navigator.clipboard.writeText(text);
      showToast(`Copied ${label}`);
    } catch {
      showToast(text);
    }
  }

  const categories = createMemo(() => {
    const f = feed();
    const seen = new Set<string>();
    for (const item of f.items) {
      seen.add(item.category.toLowerCase());
    }
    return ["all", ...Array.from(seen)];
  });

  const filteredItems = createMemo((): RSSCartridgeItem[] => {
    const f = feed();
    const active = catFilter();
    if (active === "all") return f.items;
    return f.items.filter((it) => it.category.toLowerCase() === active);
  });

  const activeItem = createMemo((): RSSCartridgeItem | null => {
    const id = activeGameId();
    if (!id) return null;
    try {
      const f = feed();
      return f.items.find((it) => it.id.toLowerCase() === id) ?? null;
    } catch {
      return null;
    }
  });

  function playableUrlsFor(item: RSSCartridgeItem): string[] {
    // Prefer same-origin mirrored cartridge archive (CORS-safe on GitHub Pages & local serve),
    // falling back to the RSS enclosure downloadUrl.
    const candidates = [`cartridges/${item.id}.gbcart.tar.gz`, item.downloadUrl];
    return Array.from(new Set(candidates.filter(Boolean)));
  }

  return (
    <ConsoleShell
      badge="GAMES"
      toast={toast()}
      leftSlot={
        activeGameId() ? (
          <>
            <button type="button" class="gb-nav-back gb-pixel" onClick={backToList}>
              <TbOutlineArrowLeft size={15} />
              <span>Games</span>
            </button>
            <Show when={activeItem()}>
              {(it) => <span class="gb-nav-title gb-pixel">{it().title}</span>}
            </Show>
          </>
        ) : undefined
      }
      rightSlot={
        <ColorSwatchPicker
          compact
          value={theme()}
          onChange={(protoKey, label) => {
            setTheme(protoKey);
            showToast(`Previewing ${label}`);
          }}
        />
      }
    >
      <Errored
        fallback={(err, reset) => (
          <OSPanel title="Game Feed Error" badge="OFFLINE">
            <p class="gb-help">{err instanceof Error ? err.message : String(err)}</p>
            <div class="gb-row">
              <button type="button" class="gb-btn primary" onClick={reset}>
                Try Again
              </button>
              <a class="gb-btn" href="feed.xml">
                Open feed.xml
              </a>
            </div>
          </OSPanel>
        )}
      >
        <Loading
          fallback={
            <OSPanel title="Loading Games" badge="RSS 2.0">
              <p class="gb-help">Reading signed GAYMBOIII game feed...</p>
            </OSPanel>
          }
        >
          <Show
            when={activeItem()}
            fallback={
              <>
                <OSPanel
                  title={feed().title}
                  badge={`${feed().items.length} ${feed().items.length === 1 ? "GAME" : "GAMES"}`}
                >
                  <p class="gb-help">
                    Play any cartridge right here in the browser simulator, download it to your
                    phone, or copy this feed URL for <strong>Console Setup</strong> on your
                    GAYMBOIII.
                  </p>
                  <div class="gb-row" style={{ "margin-bottom": "14px" }}>
                    <button
                      type="button"
                      class="gb-btn primary"
                      onClick={() => copyText(absoluteFeedUrl(), "Game Feed URL")}
                    >
                      <TbOutlineCopy size={17} />
                      <span>Copy Game Feed URL</span>
                    </button>
                  </div>
                  <Show when={categories().length > 2}>
                    <div class="gb-filter-row" role="tablist" aria-label="Filter by category">
                      <For each={categories()}>
                        {(cat) => (
                          <button
                            type="button"
                            class={`gb-chip gb-pixel${catFilter() === cat ? " active" : ""}`}
                            onClick={() => setCatFilter(cat)}
                          >
                            {cat === "all" ? "All" : formatCategoryLabel(cat)}
                          </button>
                        )}
                      </For>
                    </div>
                  </Show>

                  <div class="gb-shelf-grid">
                    <For each={filteredItems()}>
                      {(item) => {
                        const kb = Math.max(1, Math.ceil(item.sizeBytes / 1024));
                        const playable = item.runtime === "elm-canvas-v1" || item.runtime === "wasm-canvas-v1";
                        return (
                          <PhysicalCartridge
                            title={item.title}
                            esrb={item.esrb}
                            category={formatCategoryLabel(item.category)}
                            descriptors={item.descriptors}
                            summary={item.summary}
                            version={item.version}
                            sizeKB={kb}
                            coverUrl={item.coverUrl}
                            onSelect={playable ? () => launchGame(item) : undefined}
                            actionSlot={
                              <div class="gb-cart-btn-row">
                                <Show when={playable}>
                                  <button
                                    type="button"
                                    class="gb-btn primary sm gb-cart-play-btn"
                                    onClick={() => launchGame(item)}
                                  >
                                    <TbOutlinePlayerPlay size={15} />
                                    <span>Play</span>
                                  </button>
                                </Show>
                                <a
                                  class={`gb-btn sm${playable ? " gb-cart-dl-icon" : " primary"}`}
                                  style={playable ? undefined : { width: "100%" }}
                                  href={item.downloadUrl}
                                  download
                                  title={`Download ${item.title} cartridge (.gbcart.tar.gz)`}
                                  aria-label={`Download ${item.title}`}
                                >
                                  <TbOutlineDownload size={15} />
                                  <Show when={!playable}>
                                    <span>Download</span>
                                  </Show>
                                </a>
                              </div>
                            }
                          />
                        );
                      }}
                    </For>
                  </div>
                </OSPanel>

                <footer class="gb-footer-bar">
                  <div class="gb-pixel">GAYMBOIII · GAME LIBRARY</div>
                  <details class="gb-tech-drawer">
                    <summary>Feed &amp; publisher details</summary>
                    <div class="gb-tech-body">
                      <div class="gb-row" style={{ "margin-bottom": "12px" }}>
                        <button
                          type="button"
                          class="gb-btn sm"
                          onClick={() => copyText(absoluteFeedUrl(), "RSS feed link")}
                        >
                          <TbOutlineCopy size={15} />
                          <span>Copy RSS Feed Link</span>
                        </button>
                        <a class="gb-btn sm" href="feed.xml">
                          <TbOutlineRss size={15} />
                          <span>RSS Feed (XML)</span>
                        </a>
                      </div>
                      <div class="gb-field">
                        <label>Publisher ID</label>
                        <div class="gb-code-box gb-mono">{feed().publisherId || "unknown"}</div>
                      </div>
                      <div class="gb-field">
                        <label>
                          <span>Ed25519 Public Key</span>
                          <button
                            type="button"
                            class="gb-btn sm"
                            onClick={() => copyText(feed().pubkeyHex, "publisher key")}
                          >
                            Copy Key
                          </button>
                        </label>
                        <div class="gb-code-box gb-mono">{feed().pubkeyHex}</div>
                      </div>
                      <div class="gb-field">
                        <label>RSS 2.0 Feed URL</label>
                        <div class="gb-code-box gb-mono">{absoluteFeedUrl()}</div>
                      </div>
                      <div class="gb-field">
                        <label>
                          <span>Reusable Browser Simulator (ES Module / Web Component)</span>
                          <button
                            type="button"
                            class="gb-btn sm"
                            onClick={() => copyText(absoluteSimUrl(), "simulator module URL")}
                          >
                            Copy URL
                          </button>
                        </label>
                        <div class="gb-code-box gb-mono">{absoluteSimUrl()}</div>
                      </div>
                      <Show when={feed().sourceCommit || feed().toolCommit}>
                        <div class="gb-grid2">
                          <Show when={feed().sourceCommit}>
                            <div class="gb-field">
                              <label>Library Source Commit</label>
                              <div class="gb-code-box gb-mono" title={feed().sourceCommit}>
                                {feed().sourceCommit.slice(0, 12)}
                              </div>
                            </div>
                          </Show>
                          <Show when={feed().toolCommit}>
                            <div class="gb-field">
                              <label>Catalog Tool Commit</label>
                              <div class="gb-code-box gb-mono" title={feed().toolCommit}>
                                {feed().toolCommit.slice(0, 12)}
                              </div>
                            </div>
                          </Show>
                        </div>
                      </Show>
                    </div>
                  </details>
                </footer>
              </>
            }
          >
            {(item) => (
              <div class="gb-play-view">
                <RG35XXProSim
                  cartridgeId={item().id}
                  title={item().title}
                  coverUrl={item().coverUrl}
                  theme={theme()}
                  urls={playableUrlsFor(item())}
                  onExit={backToList}
                />

                <div class="gb-play-meta">
                  <div class="gb-play-meta-head">
                    <span class="gb-esrb gb-pixel">ESRB {item().esrb}</span>
                    <span class="gb-pill gb-pixel">{formatCategoryLabel(item().category)}</span>
                    <span class="gb-sub gb-mono">v{item().version}</span>
                  </div>
                  <Show when={item().summary}>
                    <p class="gb-help" style={{ margin: "6px 0 10px" }}>
                      {item().summary}
                    </p>
                  </Show>
                  <div class="gb-row">
                    <button type="button" class="gb-btn sm" onClick={backToList}>
                      <TbOutlineArrowLeft size={15} />
                      <span>All Games</span>
                    </button>
                    <a class="gb-btn sm" href={item().downloadUrl} download>
                      <TbOutlineDownload size={15} />
                      <span>Download Cartridge</span>
                    </a>
                  </div>
                </div>
              </div>
            )}
          </Show>
        </Loading>
      </Errored>
    </ConsoleShell>
  );
}

render(() => <StorefrontApp />, document.getElementById("root")!);
