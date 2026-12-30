// Tauri 2: commands, and a scheme of its own.
import { byFetch, run } from "./bench.js";

const { invoke } = window.__TAURI__.core;

run({
  ways: {
    fetch: byFetch("bench://localhost"),
    calls: {
      now: i => invoke("now", { i: String(i) }),
      download: async size => new Uint8Array(await invoke("data", { size })),     // bytes as they are, both ways
      upload: bytes => invoke("upload", bytes),
      total: order => invoke("total", { order }),
    },
  },
  plan: () => invoke("plan"),
  ready: at => invoke("ready", { at: String(at) }),
  done: results => invoke("done", { results }),
});
