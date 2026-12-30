// Wails v3: methods of a service, and the handler of its asset server. The file bench.js there is made by `wails3 generate bindings`.
import { Data, Done, Now, Plan, Ready, Total, Upload } from "./bindings/bench-wails3/bench.js";
import { byFetch, fromBase64, run, toBase64 } from "./bench.js";

run({
  ways: {
    fetch: byFetch(""),
    calls: {
      now: i => Now(String(i)),
      download: async size => fromBase64(await Data(size)),     // a []byte is base64 in JSON
      upload: bytes => Upload(toBase64(bytes)),
      total: order => Total(order),
    },
  },
  plan: Plan,
  ready: at => Ready(String(at)),
  done: Done,
});
