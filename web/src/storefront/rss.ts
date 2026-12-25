declare const __GB_CATALOG_DOMAIN__: string;

export const GB_NS = `https://${__GB_CATALOG_DOMAIN__}/ns/cartridge/1.0`;

export interface RSSCartridgeItem {
  id: string;
  title: string;
  version: string;
  versionCode: number;
  summary: string;
  esrb: string;
  descriptors: string[];
  category: string;
  runtime: string;
  sortWeight: number;
  downloadUrl: string;
  sizeBytes: number;
  coverUrl: string;
  sha256: string;
}

export interface RSSGameFeed {
  title: string;
  link: string;
  description: string;
  lastBuildDate: string;
  publisherId: string;
  pubkeyHex: string;
  toolCommit: string;
  sourceCommit: string;
  items: RSSCartridgeItem[];
}

function childText(parent: Element, local: string, ns?: string): string {
  const list = ns ? parent.getElementsByTagNameNS(ns, local) : parent.getElementsByTagName(local);
  if (list.length === 0) return "";
  return (list[0].textContent ?? "").trim();
}

function gbText(parent: Element, local: string): string {
  const byNS = childText(parent, local, GB_NS);
  if (byNS) return byNS;
  return childText(parent, `gb:${local}`);
}

function gbAllText(parent: Element, local: string): string[] {
  const byNS = parent.getElementsByTagNameNS(GB_NS, local);
  const nodes = byNS.length > 0 ? byNS : parent.getElementsByTagName(`gb:${local}`);
  const out: string[] = [];
  for (let i = 0; i < nodes.length; i++) {
    const v = (nodes[i].textContent ?? "").trim();
    if (v) out.push(v);
  }
  return out;
}

function gbAttr(parent: Element, local: string, attr: string): string {
  const byNS = parent.getElementsByTagNameNS(GB_NS, local);
  const nodes = byNS.length > 0 ? byNS : parent.getElementsByTagName(`gb:${local}`);
  if (nodes.length === 0) return "";
  return (nodes[0].getAttribute(attr) ?? "").trim();
}

export async function fetchRSSFeed(feedUrl = "feed.xml"): Promise<RSSGameFeed> {
  const res = await fetch(feedUrl, {
    headers: { Accept: "application/rss+xml, application/xml, text/xml" },
    cache: "no-cache",
  });
  if (!res.ok) {
    throw new Error(`Could not load game feed (HTTP ${res.status})`);
  }
  const xmlText = await res.text();
  const doc = new DOMParser().parseFromString(xmlText, "application/xml");
  if (doc.querySelector("parsererror")) {
    throw new Error("Game feed XML could not be parsed");
  }
  const channel = doc.querySelector("channel");
  if (!channel) {
    throw new Error("Game feed is missing <channel>");
  }

  const itemEls = Array.from(channel.getElementsByTagName("item"));
  const items: RSSCartridgeItem[] = itemEls.map((el) => {
    const enc = el.getElementsByTagName("enclosure")[0];
    const id = gbText(el, "id");
    return {
      id,
      title: childText(el, "title") || id,
      version: gbText(el, "version") || "1.0.0",
      versionCode: Number.parseInt(gbText(el, "versionCode") || "1", 10) || 1,
      summary: childText(el, "description"),
      esrb: gbText(el, "esrb") || "RP",
      descriptors: gbAllText(el, "contentDescriptor"),
      category: gbText(el, "category") || "arcade",
      runtime: gbText(el, "runtime") || "elm-canvas-v1",
      sortWeight: Number.parseInt(gbText(el, "sortWeight") || "0", 10) || 0,
      downloadUrl: enc?.getAttribute("url")?.trim() ?? "",
      sizeBytes: Number.parseInt(enc?.getAttribute("length") ?? "0", 10) || 0,
      coverUrl: gbAttr(el, "cover", "url") || `covers/${id}.png`,
      sha256: gbText(el, "sha256"),
    };
  });

  return {
    title: childText(channel, "title") || "GAYMBOIII Games",
    link: childText(channel, "link"),
    description: childText(channel, "description"),
    lastBuildDate: childText(channel, "lastBuildDate"),
    publisherId: gbText(channel, "publisherId"),
    pubkeyHex: gbText(channel, "pubkey"),
    toolCommit: gbText(channel, "toolCommit"),
    sourceCommit: gbText(channel, "sourceCommit"),
    items,
  };
}
