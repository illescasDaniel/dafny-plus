// Electron: ipcRenderer.invoke behind a contextBridge (preload.js), and protocol.handle.
import { byFetch, run } from "./bench.js";

const { bench } = window;

run({
  ways: {
    fetch: byFetch(""),
    calls: { now: i => bench.now(String(i)), download: bench.data, upload: bench.upload, total: bench.total },     // objects and bytes as they are
  },
  plan: bench.plan,
  ready: at => bench.ready(String(at)),
  done: bench.done,
});
