import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";

export default defineConfig({
  base: "./",
  plugins: [react()],
  build: { modulePreload: { polyfill: false } },   // there is one script, so nothing to preload
});
