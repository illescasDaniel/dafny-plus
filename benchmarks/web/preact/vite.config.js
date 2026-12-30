import { defineConfig } from "vite";
import preact from "@preact/preset-vite";

export default defineConfig({
  base: "./",
  plugins: [preact()],
  build: { modulePreload: { polyfill: false } },   // there is one script, so nothing to preload
});
