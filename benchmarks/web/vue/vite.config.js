import { defineConfig } from "vite";
import vue from "@vitejs/plugin-vue";

export default defineConfig({
  base: "./",
  plugins: [vue()],
  build: { modulePreload: { polyfill: false } },   // there is one script, so nothing to preload
});
