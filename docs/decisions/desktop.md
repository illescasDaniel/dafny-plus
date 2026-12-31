---
id: DOC-014
title: Desktop programs in the web view of the system
summary: Why windows show pages in the web view that the system has, why pages call functions that return tasks, how requests are answered without a server, how the GPU and WebGPU are chosen, and what was rejected
type: decision
status: current
updated: 2026-12-30
verified: 2026-12-31 17d7522
covers: [packages/plus-desktop/src, packages/plus-http/src/Handling.dfy, packages/plus-http/src/Assets.dfy, tools/desktop-live]
related: [DOC-005, DOC-007, DOC-009]
supersedes:
superseded_by:
---

# Desktop programs in the web view of the system

Desktop programs with a page as their window, as Wails and pywebview make them, in Dafny, as one executable, and drawn by the GPU.

## Choice

- **The web view of the system:** WebKitGTK, WKWebView, WebView2. Programs stay at a few megabytes, and the system repairs the engine.
- **Functions that return tasks.** The page calls `dafny.add("milk")`, and the function answers with a `Task`: what is to be done, as a value, as a [plan](plans.md) is for databases. So a
  function that runs at the same time as others cannot race them, a test plays the answers of the user, and a proof can say what a call never asks for (`AsksOnly`). `dafny-plus derive` writes the
  list of the calls from `{:call}`, and the program writes their types for TypeScript.
- **Calls are messages, bytes are requests.** A call goes through the message channel of the web view, which took a third of the time of a request and lets three times as many through at once. The
  channel is open to frames of other sites too, so each call carries a random key that only the page of the program gets. Pictures and files stay with `fetch`, where nothing is turned into JSON.
- **HTTP without a network.** The page's requests are intercepted by the web view and given to a `Handler`, the trait of the server, which moved to `plus-http` for this. So
  no port is open that other programs or sites could use, and services, tests and pages are the same as on the web.
- **Called directly from C#,** with `DllImport`, the Objective-C runtime and hand-made COM. No package: those for WebView2 need COM of .NET, which Native AOT
  does not have, and those for GTK bring megabytes. All three are compiled into every program, and one is used.
- **Decisions in Dafny.** Where a window may go, what a request from another origin gets and how redirects work are functions with proofs. C# only asks.
- **Pages of other sites get nothing.** A program can let them into a window (`origins`), and an address like `app://localhost/pay` is easy to guess. So each web view is asked who wants
  something, as well as it can say: WebKitGTK keeps other sites away from `app:` by itself, WebView2 shows `Origin` and `Referer`, and a request with none of them is refused unless the window itself goes there, and on macOS only `_frame` of the task
  tells it, which Apple does not document. Without it a window with `origins` does not open there. What the headers mean is decided in Dafny, with a proof (`StrangersGetNothing`).
- **WebGPU on Linux from a browser that is there.** WebKitGTK has none, so `webgpu := true` opens the installed Chrome, Chromium or Edge as an app window. The program talks to it over a pipe and not a
  port, and answers its requests by `Fetch.enable`, with the same rules as elsewhere. The page is loaded only after Chrome has said that it has the page's functions: these go to another of its processes
  than the address, which was faster in about 1 of 400 windows on a busy computer. That costs 16 ms.
- **Installers written here.** A `.deb` is three small files in an archive, so the tool writes it byte by byte, and no Debian is needed. `.dmg` and `.msi` need their systems: the tool writes scripts
  that use only what macOS and Windows have themselves.
- **The GPU as a wish and a report.** Web views choose well most of the time, and leave windows empty on some drivers. So there is `Auto`, `Always` and `Never`, and `Graphics()`, which
  names the renderer. On Linux `Auto` paints without one where no GPU is there to draw with (no render node in `/dev/dri`, no driver of NVIDIA, no `/dev/dxg` of WSL): WebKitGTK would put the
  page together as for a GPU, with the processor doing it, which was measured at 90 MB more and a start 25 ms later than painting it directly, as Wails does everywhere.

## Rejected

- **A server on 127.0.0.1,** as pywebview does by default: every program on the machine, and every site in the browser, can reach it, so it needs tokens. `At(url)`
  is there for those who want it.
- **Only handlers,** which was the first version: `Handle` got a request and wrote its answer, so each program took apart paths and JSON for what is a call of a function. It is still there under it.
- **A `Handle` that is a function of the request alone:** it cannot ask for a file and then go on. With a state that it returns, two calls at once would have to wait for each other. Tasks do both.
- **Menus and icons drawn by the page:** they would look the same everywhere and belong nowhere, and screen readers and the keys of the system do not know them.
- **Shipping Chromium:** the same engine everywhere, for 100 MB more.
- **Drawing without a page** (wgpu, Skia): another library, with all of text, input and accessibility still to do. For shaders there is WebGL, and WebGPU where the
  web view has it.
- **macOS and Windows later:** the interface would have followed GTK. They were written together, and CI opens windows on all three.

## Consequences

- Three engines: a page has to be tried on each. WebGPU on Linux is a fourth one, whose windows have no bar for a menu.
- Workarounds for WebKitGTK, all in `DesktopGtkExterns.cs` and named there. The largest: reading a request whose body is a `Blob` ends the program, so a script in the page
  sends bodies as bytes, and those that did not come from it are refused.
- The externs are the largest unproved part of the repository. `tools/desktop-live` tries 50 things in real windows, for each choice of GPU.
- Machines of CI have no GPU, or a virtual one for macOS, so that a real one draws is seen on machines of people only. On the one with an Intel processor WebKit cannot draw WebGL at all, and
  the live check leaves that out there, and says so.
