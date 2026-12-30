// pywebview: the methods of js_api, and a WSGI application on a port of 127.0.0.1.
import { byFetch, fromBase64, run, toBase64 } from "./bench.js";

const there = new Promise(resolve => { if (window.pywebview?.api?.plan) resolve(); else addEventListener("pywebviewready", resolve); });
const api = () => window.pywebview.api;

run({
  ways: {
    fetch: byFetch(""),
    calls: {
      now: i => api().now(String(i)),
      download: async size => fromBase64(await api().data(size)),
      upload: bytes => api().upload(toBase64(bytes)),
      total: order => api().total(order),
    },
  },
  plan: async () => { await there; return api().plan(); },
  ready: at => api().ready(String(at)),
  done: results => api().done(results),
});
