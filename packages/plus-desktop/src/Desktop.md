# Plus.Desktop

Windows that show a page, with the web view that the system has: WebKitGTK on Linux, WKWebView on macOS, WebView2 on Windows. Externs in
`DesktopExterns.cs` and one file for each system.

```dafny
var window := Desktop.New(Desktop.Options("Notes", width := 900, height := 600, data := "notes"));
var ended := window.Run(Desktop.Served(site));      // returns when the window is closed
```

## The page

| | |
|---|---|
| `Served(handler, path)` | a [handler](../../plus-http/src/Handling.md) answers: a `Site` of `Plus.Web`, [files](../../plus-http/src/Assets.md) of the program, your own. **There is no server and no open port**: `fetch("/notes")` in the page is a call of `Handle`, and no other program can make one |
| `At(url)` | a server that is there already. Scripts of that page get events, and nothing else of the program |

A handler gets `GET`, `POST`, ... with their bodies, forms, redirects to its own paths, as from a server. The origin is a secure one, so
`crypto.subtle`, modules, workers and `localStorage` work. It cannot do what needs a connection that stays: WebSockets, server-sent
events (use `Tell`), cookies, answers in pieces, byte ranges for long videos. For those run `Plus.Http.Server` and use `At`.

**Where a window goes** is decided by a function with a proof ([DesktopRules](DesktopRules.md)): its own pages and `origins` stay in it, a click on any other
`https:`, `http:` or `mailto:` link opens the browser, and the rest, such as a script that goes to another site or `file:`, does not happen.

### Pages of other sites

Without `origins` there are none in the window, not even in a frame. A site in `origins` can be in a frame or in the whole window, and stays a stranger to the program:

- Its requests do not get to the handler, not even those for a picture or a script. The user can go back from it; on macOS and Windows a link of it can lead back too.
- It gets no events. While it fills the window, `Tell` does nothing, and `Evaluate` and `Graphics` answer `ScriptFailed`.
- It cannot read what the user copied. On Linux only pages of the program can, in windows without `origins`; elsewhere the web view asks the user.

On macOS only an unofficial part of WebKit (`_frame`) says who asks for a picture. It is used in windows with `origins` and in no others; `Run` returns `NoWebView` where it is
missing. The App Store may refuse a program for that.

An origin is written as browsers do, `https://example.com`; anything else ends `Run` with an error. With `At(url)` the page there is the program's own, and gets events and
questions wherever `origins` lets it go.

## The window

`Run` returns when the window is closed and no handler of it runs any more. The first call has to be on the first thread of the program, which is where `Main`
is; a handler can open more windows, each with its own `Run`. They close with the first one.

| | |
|---|---|
| `Close`, `SetTitle`, `Resize`, `Reshape(Normal \| Maximized \| Fullscreen)`, `Minimize`, `Focus` | from any thread; before the window opens they wait for it, after its end they do nothing |
| `Tell(name, value)` | an event for the page: `addEventListener("saved", event => event.detail)`. The value is JSON, so nothing in it can become a script |
| `Evaluate(expression)` | the value of a JavaScript expression, or of its promise. **Never build the expression from a text of somebody else** |
| `ChooseFiles`, `ChooseFolder`, `ChooseNewFile` | the dialogs of the system; no files, or `None`, when the user changed their mind |
| `Graphics()` | what draws WebGL and WebGPU, and `IsSoftware()` |

`OpenInBrowser(url)` and `DataFolder(name)` need no window.

In the page, `<a download>` asks where to save, `<input type="file">`, `alert` and `confirm` work, and `window.close()` closes the window.

## Options

| | |
|---|---|
| `width`, `height`, `minWidth`, `minHeight`, `resizable`, `shape` | sizes in the units of the page, without the frame |
| `data` | a name of the program. What the page stores is kept under it, in `DataFolder(name)`; without one it is gone when the program ends |
| `icon` | a PNG file. On macOS it is that of the dock |
| `origins` | other sites that can be shown in the window, see [above](#pages-of-other-sites) |
| `devTools` | the inspector, in the context menu |
| `gpu` | see below |

## The GPU

The page is drawn by the GPU, with WebGL and, where the web view has it, WebGPU, as in a browser. `gpu` says what to do when that is not wanted or goes wrong:

| | Linux | Windows | macOS |
|---|---|---|---|
| `Auto` | the choice of WebKitGTK; on NVIDIA's own driver without DMA-BUF, which leaves windows empty there ([WebKit 262607](https://bugs.webkit.org/show_bug.cgi?id=262607)) | the choice of WebView2 | the GPU |
| `Always` | also where WebKitGTK would not | also for drivers on its list of bad ones | the GPU |
| `Never` | the processor draws (not with NVIDIA's own driver, which has no such mode) | the processor draws | no effect: the GPU |
| WebGPU | no: WebKitGTK does not have it | yes | with the WebKit of macOS 26; not tried |

The first window decides for the program. `Graphics()` says what came out of it, so a program can choose something simpler:

```dafny
var graphics := window.Graphics();
// Graphics(webgl := "llvmpipe (LLVM 20.1.2, 256 bits)", webgpu := "")  and IsSoftware(): a machine without a GPU
```

On macOS WebKit says "Apple GPU" whatever draws, so `IsSoftware()` is only true there when it draws no WebGL at all.

This is about what the page draws. There is no module to use the GPU from Dafny itself.

## What the user needs

| | |
|---|---|
| Linux | `libwebkit2gtk-4.1-0`, 2.40 or later: Ubuntu 22.04, Debian 12, Fedora 38. Without it `Run` returns `NoWebView`, with the name of the package |
| Windows | the WebView2 runtime: part of Windows 11, and of Windows 10 with updates |
| macOS | 11.3 or later |

`Error` is `NoWebView`, `NoDisplay` (a container, ssh), `NotOpen`, `Timeout`, `ScriptFailed` or `Other`.

## Limits

- On Linux a worker of the page cannot send a body (the answer is a 501, and a line in the log): WebKitGTK crashes when a program reads some of them, so the
  page itself sends bodies in another way. `Plus-Body` is the header that marks those. For the same reason a `<form>` with a file that a script made is not sent, and the
  console of the page says so: use `fetch(url, { method: "POST", body: new FormData(form) })`. That is also the way for files on macOS, where nobody has tried a `<form>` with one.
- A page is held in memory whole, and so is each request and answer.
- Not here: menus of your own, icons in the tray, notifications, a question before a window closes, installers and app bundles, automatic updates.
- Building is only for the system that you build on: see [the tool](../../../tools/README.md).
