import { resolve } from "node:path";
import { defineConfig } from "vite";
import solid from "@solidjs/vite-plugin";
import { viteSingleFile } from "vite-plugin-singlefile";

export default defineConfig({
  root: resolve(import.meta.dirname, "storefront"),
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
