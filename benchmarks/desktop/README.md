# Desktop programs against other frameworks

The same page in the window of a small program, written with [plus-desktop](../../packages/plus-desktop/README.md) and with five other frameworks. The page asks its
program for things in the ways that the framework has, and hands over the times. Linux x64 only.

```bash
benchmarks/desktop/run.py              # builds what is not built, and measures: about 15 minutes on an idle machine
benchmarks/desktop/run.py --quick      # about a minute: to see that all of it works, not to compare
benchmarks/desktop/run.py --only plus-desktop,Electron --starts 3
```

It prints two tables, and writes them to `build/results.md`, with all single starts in `build/results.json`. Everything that is built or downloaded is in `build/`; for a new build
delete it, or use `--build`.

Needed: what [plus-desktop](../../packages/plus-desktop/src/Desktop.md#what-the-user-needs) needs, `scripts/setup.sh`, Go, Rust, Node, Python and

```bash
apt install xvfb dbus libwebkit2gtk-4.1-dev libgtk-4-dev libwebkitgtk-6.0-dev librsvg2-dev python3-venv python3-gi gir1.2-webkit2-4.1
```

## The programs

| | Web view | `fetch` goes to | Its own calls |
|---|---|---|---|
| `ours`, plus-desktop | WebKitGTK 4.1 | a handler, in the scheme `app:` | functions with `{:call}` |
| `wails2`, Wails 2, tag `webkit2_41` | WebKitGTK 4.1 | the `Handler` of its asset server | bound methods of a Go struct |
| `wails3`, Wails 3 | WebKitGTK 6.0 with GTK 4, in the sandbox of WebKit | the `Handler` of its asset server | methods of a service, over `fetch` too |
| `tauri`, Tauri 2 | WebKitGTK 4.1 | a scheme of the program, from a page of another scheme | commands, with `invoke` |
| `electron`, Electron | its own Chromium | `protocol.handle` | `ipcRenderer.invoke` behind a `contextBridge` |
| `pywebview`, pywebview | WebKitGTK 4.1 | a WSGI application on a port of 127.0.0.1, as it has no scheme | methods of `js_api` |

Each is written as the documentation of its framework says, built for release, without inspector, and with its defaults for everything that is not named here:

- **Tauri** has the release profile of its template. That of today (create-tauri-app 4.7.5) already asks for a small program: `lto`, one unit, `panic = "abort"`, `strip`.
- **Wails 2** switches the GPU off when a program says nothing about it, and plus-desktop where there is none, as on the machine of these numbers. So these two draw in
  another way than the others there.
- **Electron** is packed with `@electron/packager`, which Electron Forge uses. As root it runs with `--no-sandbox`, because Chromium refuses to start otherwise.
- **Bytes** go as they are with `fetch`, in Electron and in Tauri. The calls of Wails and pywebview pass JSON, so there they are base64, made and read by the functions of the browser. Those of plus-desktop do as well, and its programs use `fetch` for bytes, as its documentation says; so does this one.
- **JSON** is read by the usual library: `Plus.Schema` with derived types, `encoding/json`, serde, `JSON.parse`, `json`. The calls of Electron pass objects without JSON.

## What is measured

`page/bench.js` has the details. Each start gives one value for everything, and the tables have the medians.

| | |
|---|---|
| Shipped | bytes of the executable or the folder. **Not** in it: WebKitGTK and GTK, which the system has, and Python with PyGObject for pywebview |
| Page and first answer | from the start of the process until the page has loaded and its first call was answered |
| Processor until then | of all processes of the program, those of WebKit too; in steps of 10 ms for each process |
| Memory | 3 s later, when nothing happens: the proportional shares (PSS) of all its processes. What is shared with others of the system counts in part |
| One small call | 2000 calls one after the other. The program answers with its clock, and the time between two answers is one round: browsers round their own clock to a millisecond |
| Small calls, 32 at a time | 2000 calls |
| 10 MB from the program, 1 MB to the program | 10 and 50 of them, one after the other |
| JSON of 1000 objects | 200 orders of 50 KB, from objects in the page; the program adds up the prices |

So that the numbers mean what they say:

- Every answer is checked: the number of the call, the length and the bytes, the sum. A wrong one is shown as `failed`.
- No address is used twice, answers are `no-store`, and each download has another length, so none can come from a cache.
- The page and the bytes are the same everywhere. A download is made once and kept, so its making is not measured.
- The order of the programs changes with each round, and that of the two ways with each start. One start before the first round does not count.
- A start counts only when the machine was idle before and after it. All programs get a screen (Xvfb, without a window manager), a D-Bus and a home folder of the runner.

**There was no GPU** where this was measured, so the processor drew the page. With one, and with a window manager, the start and the memory can be different.
