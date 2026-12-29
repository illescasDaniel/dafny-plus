---
id: DOC-014
title: Desktop programs in the web view of the system
summary: Why windows show pages in the web view that the system has, why pages talk to a handler without a server, how the GPU is chosen, and what was rejected
type: decision
status: current
updated: 2026-12-29
verified: 2026-12-29 237a7af
covers: [packages/plus-desktop/src, packages/plus-http/src/Handling.dfy, packages/plus-http/src/Assets.dfy, tools/desktop-live]
related: [DOC-005, DOC-007, DOC-009]
supersedes:
superseded_by:
---

# Desktop programs in the web view of the system

Desktop programs with a page as their window, as Wails and pywebview make them, in Dafny, as one executable, and drawn by the GPU.

## Choice

- **The web view of the system:** WebKitGTK, WKWebView, WebView2. Programs stay at a few megabytes, and the system repairs the engine.
- **HTTP without a network.** The page's requests are intercepted by the web view and given to a `Handler`, the trait of the server, which moved to `plus-http` for this. So
  no port is open that other programs or sites could use, and services, tests and pages are the same as on the web.
- **Called directly from C#,** with `DllImport`, the Objective-C runtime and hand-made COM. No package: those for WebView2 need COM of .NET, which Native AOT
  does not have, and those for GTK bring megabytes. All three are compiled into every program, and one is used.
- **Decisions in Dafny.** Where a window may go, what a request from another origin gets and how redirects work are functions with proofs. C# only asks.
- **Pages of other sites get nothing.** A program can let them into a window (`origins`), and an address like `app://localhost/pay` is easy to guess. So each web view is asked who wants
  something, as well as it can say: WebKitGTK keeps other sites away from `app:` by itself, WebView2 sends `Origin`, `Referer` and `Sec-Fetch-Site`, and on macOS only `_frame` of the task
  tells it, which Apple does not document. Without it a window with `origins` does not open there. What the headers mean is decided in Dafny, with a proof (`StrangersGetNothing`).
- **The GPU as a wish and a report.** Web views choose well most of the time, and leave windows empty on some drivers. So there is `Auto`, `Always` and `Never`, and `Graphics()`, which
  names the renderer.

## Rejected

- **A server on 127.0.0.1,** as pywebview does by default: every program on the machine, and every site in the browser, can reach it, so it needs tokens. `At(url)`
  is there for those who want it.
- **Functions bound to JavaScript,** as in Wails: a second way to say what `Plus.Rest` says already, with types, limits and documentation.
- **Shipping Chromium:** the same engine everywhere, for 100 MB more.
- **Drawing without a page** (wgpu, Skia): another library, with all of text, input and accessibility still to do. For shaders there is WebGL, and WebGPU where the
  web view has it.
- **macOS and Windows later:** the interface would have followed GTK. They were written together, and CI opens windows on all three.

## Consequences

- Three engines: a page has to be tried on each. WebKitGTK has no WebGPU.
- Workarounds for WebKitGTK, all in `DesktopGtkExterns.cs` and named there. The largest: reading a request whose body is a `Blob` ends the program, so a script in the page
  sends bodies as bytes, and those that did not come from it are refused.
- The externs are the largest unproved part of the repository. `tools/desktop-live` tries 50 things in real windows, for each choice of GPU.
- Machines of CI have no GPU, or a virtual one for macOS, so that a real one draws is seen on machines of people only. On the one with an Intel processor WebKit cannot draw WebGL at all, and
  the live check leaves that out there, and says so.
