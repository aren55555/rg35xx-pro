import { createEffect, createMemo, createSignal } from "solid-js";
import { Errored, For, Loading, Show, render } from "@solidjs/web";
import { TbOutlineCopy, TbOutlineDownload, TbOutlineRss } from "solid-icons/tb";
import "../ui/console.css";
import "./storefront.css";
import { applyThemeToDocument } from "../ui/theme";
import { ConsoleShell } from "../ui/ConsoleShell";
import { OSPanel } from "../ui/OSPanel";
import { PhysicalCartridge } from "../ui/CartridgeCard";
import { ColorSwatchPicker } from "../ui/Controls";
import { fetchRSSFeed, type RSSCartridgeItem } from "./rss";

function formatCategoryLabel(raw: string): string {
  const low = raw.toLowerCase();
  if (low === "educational") return "Learning";
  return low.charAt(0).toUpperCase() + low.slice(1);
}

function StorefrontApp() {
  const savedTheme =
    (typeof localStorage !== "undefined" && localStorage.getItem("gb-storefront-theme")) ||
    "COLOR_THEME_PURPLE";
  const [theme, setTheme] = createSignal(savedTheme);
  const [catFilter, setCatFilter] = createSignal("all");
  const [toast, setToast] = createSignal("");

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

  // Solid 2.0 native async memo: automatically integrates with <Loading> and <Errored>.
  const feed = createMemo(() => fetchRSSFeed("feed.xml"));

  const absoluteFeedUrl = () => {
    try {
      return new URL("feed.xml", window.location.href).toString();
    } catch {
      return "feed.xml";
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

  return (
    <ConsoleShell
      badge="GAMES"
      toast={toast()}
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
          <OSPanel
            title={feed().title}
            badge={`${feed().items.length} ${feed().items.length === 1 ? "GAME" : "GAMES"}`}
          >
            <p class="gb-help">
              Download any cartridge to your phone, or copy this feed URL to add games directly in{" "}
              <strong>Console Setup</strong> on your GAYMBOIII.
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
                      actionSlot={
                        <a class="gb-btn primary sm" style={{ width: "100%" }} href={item.downloadUrl} download>
                          <TbOutlineDownload size={15} />
                          <span>Download</span>
                        </a>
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
        </Loading>
      </Errored>
    </ConsoleShell>
  );
}

render(() => <StorefrontApp />, document.getElementById("root")!);
