import { defineConfig } from "vite";

export default defineConfig({
  // `dafny-plus dev` shows this server in the window: [embed] dev in lemmata.toml has the same port.
  server: { port: 5173, strictPort: true, hmr: { protocol: "ws", host: "localhost", clientPort: 5173 } },
  build: { target: "es2022" },
});
