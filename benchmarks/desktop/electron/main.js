// The desktop benchmark with Electron: see ../page/bench.js for what each answer has to be.
const { app, BrowserWindow, ipcMain, Menu, net, protocol } = require("electron");
const path = require("node:path");
const { pathToFileURL } = require("node:url");

const MOST = 10_001_000;
let made = null;     // when the page asks for the first time

function data(size) {
  if (made === null) {
    made = Buffer.allocUnsafeSlow(MOST);
    for (let i = 0; i < MOST; i++) made[i] = (i * 7 + (i >>> 8)) % 251;
  }
  if (!(size >= 0 && size <= MOST)) throw new Error("there is less");
  return made.subarray(0, size);
}

const now = i => i + " " + process.hrtime.bigint();
const describe = bytes => bytes.length + " " + bytes[bytes.length - 1];

function total(order) {
  let sum = 0;
  for (const item of order.items) sum += item.price;
  return { count: order.items.length, sum };
}

ipcMain.handle("plan", () => process.env.BENCH_PLAN);
ipcMain.handle("now", (_, i) => now(i));
ipcMain.handle("data", (_, size) => data(size));
ipcMain.handle("upload", (_, bytes) => describe(bytes));
ipcMain.handle("total", (_, order) => total(order));
ipcMain.handle("ready", (_, at) => { process.stdout.write("ready " + at + "\n"); });
ipcMain.handle("done", (_, results) => { process.stdout.write("done " + results + "\n", () => app.quit()); });

// The same for fetch(). The page has this scheme too, as the documentation recommends, and not file://.
protocol.registerSchemesAsPrivileged([{ scheme: "app", privileges: { standard: true, secure: true, supportFetchAPI: true, stream: true } }]);

async function answer(request) {
  const url = new URL(request.url), kind = type => ({ headers: { "Content-Type": type, "Cache-Control": "no-store" } });
  switch (url.pathname) {
    case "/api/now": return new Response(now(url.searchParams.get("i")), kind("text/plain"));
    case "/api/data": return new Response(data(Number(url.searchParams.get("size"))), kind("application/octet-stream"));
    case "/api/upload": return new Response(describe(new Uint8Array(await request.arrayBuffer())), kind("text/plain"));
    case "/api/total": return Response.json(total(await request.json()));
  }
  const name = url.pathname === "/" ? "/index.html" : url.pathname, root = path.join(__dirname, "page"), file = path.join(root, name);
  if (!file.startsWith(root + path.sep)) return new Response("", { status: 404 });
  return net.fetch(pathToFileURL(file).toString());
}

app.whenReady().then(() => {
  protocol.handle("app", answer);
  Menu.setApplicationMenu(null);
  const window = new BrowserWindow({ title: "Desktop benchmark", width: 800, height: 600, webPreferences: { preload: path.join(__dirname, "preload.js") } });
  window.loadURL("app://bench/");
});

app.on("window-all-closed", () => app.quit());
