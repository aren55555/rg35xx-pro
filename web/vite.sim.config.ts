import { resolve } from "node:path";
import { defineConfig } from "vite";
import solid from "@solidjs/vite-plugin";

export default defineConfig({
  plugins: [solid()],
  build: {
    outDir: resolve(import.meta.dirname, "../internal/cartridge/simdist"),
    emptyOutDir: true,
    target: "es2020",
    cssCodeSplit: false,
    lib: {
      entry: resolve(import.meta.dirname, "src/sim/standalone.tsx"),
      formats: ["es"],
      fileName: () => "rg35xx-pro-sim.js",
    },
  },
});
