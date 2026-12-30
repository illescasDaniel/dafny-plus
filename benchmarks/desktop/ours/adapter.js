// plus-desktop: the functions with {:call} in src/Main.dfy, and a handler of the program for what the page fetches. Bytes always go with fetch.
import { byFetch, run } from "./bench.js";

const post = (path, body) => fetch(path, { method: "POST", body });

run({
  ways: { fetch: byFetch(""), calls: { ...byFetch(""), now: i => dafny.now(i), total: order => dafny.totalOf(order) } },
  plan: async () => (await fetch("/api/plan", { cache: "no-store" })).text(),
  ready: at => post("/api/ready", String(at)),
  done: text => post("/api/done", text),
});
