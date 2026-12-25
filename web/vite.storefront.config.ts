import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { defineConfig } from "vite";
import solid from "@solidjs/vite-plugin";
import { viteSingleFile } from "vite-plugin-singlefile";

function loadCatalogDomain(): string {
  const raw = readFileSync(resolve(import.meta.dirname, "../config/catalog.toml"), "utf8");
  const match = raw.match(/^\s*domain\s*=\s*"([^"]+)"/m);
  if (!match || !match[1]) {
    throw new Error("config/catalog.toml is missing catalog.domain");
  }
  return match[1].trim();
}

const catalogDomain = loadCatalogDomain();

export default defineConfig({
  root: resolve(import.meta.dirname, "storefront"),
  define: {
    __GB_CATALOG_DOMAIN__: JSON.stringify(catalogDomain),
  },
  plugins: [solid(), viteSingleFile()],
  build: {
    outDir: resolve(import.meta.dirname, "../internal/cartridge/storefrontdist"),
    emptyOutDir: true,
    target: "es2020",
    assetsInlineLimit: 100000000,
    cssCodeSplit: false,
    rollupOptions: {
      input: resolve(import.meta.dirname, "storefront/index.html"),
    },
  },
});
