// Each of these ends with a value that src/Main.dfy knows.
const echo = async (path, init) => (await fetch(path, init)).json();
const body = async (value, headers) => (await echo("/echo", { method: "POST", body: value, headers })).body;
const withXhr = value => new Promise((yes, no) => {
  const x = new XMLHttpRequest();
  x.open("POST", "/echo");
  x.onload = () => yes(JSON.parse(x.responseText));
  x.onerror = () => no("no answer");
  x.send(value);
});
const form = () => { const f = new FormData(); f.append("n", "v"); f.append("f", new File(["file!"], "a.txt")); return f };
const isWhole = text => text.includes('name="n"') && text.includes("\r\nfile!\r\n");

const checks = {
  get: async () => { const r = await echo("/echo?a=1&b=%20"); return [r.verb, r.path, r.query, r.host, r.site, r.origin].join(" ") },
  text: () => body("h\u00e9 \u{1f600}"),
  json: async () => { const r = await echo("/echo", { method: "PUT", body: '{"a":1}', headers: { "Content-Type": "application/json" } }); return r.verb + r.type + r.body },
  remove: async () => (await echo("/echo", { method: "DELETE" })).verb,
  blob: async () => { const r = await echo("/echo", { method: "POST", body: new Blob(["blob!"], { type: "a/b" }) }); return r.type + " " + r.body },
  form: async () => isWhole(await body(form())),
  search: () => body(new URLSearchParams({ q: "1 2" })),
  longText: async () => { const all = "\u00e9".repeat(100000) + "end"; return await body(all) === all },   // more bytes than letters
  bytes: () => body(new Uint8Array([104, 105])),
  request: async () => (await (await fetch(new Request("/echo", { method: "POST", body: new Blob(["r"]) }))).json()).body,
  xhr: async () => (await withXhr("abc")).body,
  xhrBlob: async () => { const r = await withXhr(new Blob(["bl"], { type: "a/b" })); return r.type + " " + r.body },
  xhrForm: async () => isWhole((await withXhr(form())).body),
  large: async () => (await body("x".repeat(3000000))).length,
  largeAnswer: async () => (await (await fetch("/large")).arrayBuffer()).byteLength,
  missing: async () => { const r = await fetch("/missing"); return r.status + " " + r.headers.get("content-type") },
  header: async () => (await fetch("/created")).headers.get("x-made"),
  created: async () => (await fetch("/created")).status,
  redirect: async () => { const r = await echo("/moved", { method: "POST", body: "x" }); return r.verb + r.query + r.body },
  halt: async () => (await fetch("/halt")).status,
  many: async () => (await Promise.all(Array.from({ length: 200 }, (_, i) => echo("/echo?" + i)))).every((r, i) => r.query === String(i)),
  abort: () => { const a = new AbortController(); a.abort(); return fetch("/echo", { signal: a.signal }).then(() => "answered", e => e.name) },
  worker: () => new Promise(done => { const w = new Worker("/worker.js"); w.onmessage = e => done(e.data); w.onerror = () => done("failed") }),
  module: async () => (await import("/module.js")).answer,
  secure: () => isSecureContext && !!crypto.subtle,
  stored: () => { localStorage.setItem("a", "b"); return localStorage.getItem("a") },
  stranger: () => fetch("https://example.com/").then(() => "answered", () => "refused"),
  leaves: () => new Promise(done => { location.href = "https://example.com/"; setTimeout(() => done("stays"), 500) }),
  frame: () => new Promise(done => {
    const f = document.createElement("iframe");
    f.src = "https://example.com/";
    document.body.append(f);
    setTimeout(() => { let inside = "strange"; try { inside = f.contentDocument.URL } catch { } f.remove(); done(inside) }, 700);
  }),
  own: () => new Promise(done => {
    const f = document.createElement("iframe");
    f.onload = () => { done(f.contentDocument.body.textContent.includes('"verb":"GET"')); f.remove() };
    f.src = "/echo";
    document.body.append(f);
  }),
  culture: async () => (await fetch("/words.de.json")).json(),
  srcdoc: () => new Promise(done => {
    addEventListener("message", event => { f.remove(); done(event.data) }, { once: true });
    const f = document.createElement("iframe");
    f.srcdoc = `<script>fetch("/echo", { method: "POST", body: "inside" }).then(r => r.json()).then(r => parent.postMessage(r.body, "*"), e => parent.postMessage(String(e), "*"))</` + `script>`;
    document.body.append(f);
  }),
  madeFile: () => new Promise(done => {
    const sink = Object.assign(document.createElement("iframe"), { name: "sink" });
    const f = Object.assign(document.createElement("form"), { method: "post", action: "/echo", enctype: "multipart/form-data", target: "sink" });
    const input = Object.assign(document.createElement("input"), { type: "file", name: "f" });
    const files = new DataTransfer();
    files.items.add(new File(["made"], "a.txt"));
    input.files = files.files;
    f.append(input);
    document.body.append(sink, f);
    f.submit();
    f.requestSubmit();
    setTimeout(() => { sink.remove(); f.remove(); done("alive") }, 500);
  }),
  webgl: () => {
    const gl = document.getElementById("canvas").getContext("webgl", { preserveDrawingBuffer: true });
    if (!gl) return "none";
    gl.clearColor(1, 0.4, 0.2, 1);
    gl.clear(gl.COLOR_BUFFER_BIT);
    const pixel = new Uint8Array(4);
    gl.readPixels(5, 5, 1, 1, gl.RGBA, gl.UNSIGNED_BYTE, pixel);
    return pixel.some(x => x) ? pixel.join(" ") : `nothing is drawn, error ${gl.getError()}, lost: ${gl.isContextLost()}`;
  },
};

window.check = async name => { try { return await checks[name]() } catch (error) { return "failed: " + error } };
addEventListener("greet", event => { document.getElementById("heard").textContent += JSON.stringify(event.detail) });
addEventListener("start", () => fetch("/start", { method: "POST" }));
