import { defineConfig } from "vite";
import { svelte } from "@sveltejs/vite-plugin-svelte";

export default defineConfig({
  base: "./",
  plugins: [svelte()],
  build: { modulePreload: { polyfill: false } },   // there is one script, so nothing to preload
});
