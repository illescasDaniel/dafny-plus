import { defineConfig } from "vite";
import solid from "@solidjs/vite-plugin";

export default defineConfig({
  base: "./",
  plugins: [solid()],
  build: { modulePreload: { polyfill: false } },   // there is one script, so nothing to preload
});
