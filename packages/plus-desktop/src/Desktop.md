# Plus.Desktop

Windows that show a page, with the web view that the system has: WebKitGTK on Linux, WKWebView on macOS, WebView2 on Windows. Externs in
`DesktopExterns.cs` and one file for each system.

```dafny
module Desk {
  import opened Plus.Desktop

  function {:call} Greet(name: string): Task<string> { Done("Hello " + name) }
}

method Main() decreases * {
  Start(Options("Hello", width := 480, height := 320), DeskDerived.Calls());      // returns when the window is closed
}
```

The page is `web/index.html`, and `await dafny.greet("Ana")` in it calls the function. `DeskDerived` is what `dafny-plus derive src` writes; without that step, name
the calls yourself: `[Call("greet", Strings(), Strings(), Greet)]`.

The page can be [in Dafny as well](../../plus-ui/README.md): then `page` is `"page"`, and `derive` writes the functions for that side too. [jars](../../../examples/jars/README.md) has not a line of anything else.

## Start

| | |
|---|---|
| `calls` | the functions that the page can call |
| `page` | the folder of the page, the one with `index.html`. `"web"` when it is not said; it is `folder` of [`[embed]`](../../../tools/README.md#embed-a-page-in-the-program) in `lemmata.toml` |
| `answer` | a function for requests that are no files: `Request -> Option<Task<Response>>`. For bytes, which are no JSON |
| `site` | a [handler](../../plus-http/src/Handling.md) for all others, such as a `Site` of `Plus.Web` with a database |
| `menu`, `tray`, `closing` | [below](#menus-tray-closing) |
| `closed`, `endsWithin` | [what still runs](#when-the-window-is-closed) when the window is closed |

No port is open, so no other program and no other site can call anything.

### Calls

The input is read with a [schema](../../plus-core/src/Schema.md) before the function sees it, and what comes out is written with one. In the page a call is a promise; when something is
wrong with the input, or the function ends in `Stop("Who?")`, it fails with an `Error` that has this message. Several parameters are one object in the page:
`function {:call} Keep(name: string, text: string)` is `dafny.keep({ name: "a", text: "b" })`. Calls run at the same time, up to 64 of them.

`dafny` is there for the page of the window, and not for frames in it. A page in TypeScript gets [the types](../../../tools/README.md#embed-a-page-in-the-program) as well.

### Tasks

A function changes nothing. What it wants done is in the value that it returns, a `Task`, and `Start` does it. So a function can be proved, and tested without a window:

```dafny
function {:call} Export(text: string): Task<Option<string>> {
  ChooseNewFile("notes.txt").Then((path: Option<string>) =>
    if path.None? then Done(None) else WriteText(path.value, text).As(path))
}
```

| | |
|---|---|
| `Done(value)`, `Stop(message)` | the ends |
| `.Then(x => task)`, `.And(task)`, `.Map(x => value)`, `.As(value)` | what comes after |
| `.Else(message => task)`, `Try(task)` | after a `Stop`; `Try` ends in a `Result` |
| `ForEach(items, x => task)` | one after the other |
| `ChooseFile`, `ChooseFiles`, `ChooseFolder`, `ChooseNewFile` | the dialogs of the system. `None`, or no files: the user changed their mind |
| `ReadText`, `ReadBytes`, `IsThere`, `WriteText`, `WriteBytes`, `DeleteFile`, `OwnFolder` | files |
| `Tell(name, value)` | an event for the pages of all windows: `addEventListener("saved", event => event.detail)` |
| `Evaluate(expression)` | the value of JavaScript in the page. **Never build it from a text of somebody else** |
| `SetTitle`, `Resize`, `Reshape`, `Minimize`, `Hide`, `Show`, `Close` | the window of the page that called |
| `OpenWindow(options, path)` | another window; ends when it is closed |
| `Mark`, `Notify`, `Browse`, `Graphics` | an item of a menu, a message of the system, a link for the browser, who draws |
| `Fetch(schema, GET, "/notes")`, `AskTheSite(request)` | the `site`, as `fetch` in the page would |
| `Now`, `Nanoseconds`, `Wait` | time |

`Cell("notes", ListOf(NoteSchema()), [])` is a value that all calls share until the program ends: `Read()`, `Write(value)`, and `Change(old => new)`, which loses nothing when two calls do it at the same time.

**Tests:** `Play(task, question => reply)` says how a task ends when the system gives these replies, and what it asked for. **Proofs:** `AsksOnly(task, rule)` says that a task asks for
nothing else, whatever the replies are; for example that it writes only to the file that the user chose. `AsksOnce`, `AsksThen`, `AsksMap` and `AsksElse` are the steps, and `CallAsks` says that an input that
breaks the schema asks for nothing.

### Menus, tray, closing

```dafny
// import opened Plus.DesktopRules: Cut, Copy, Quit and the others
Start(options, calls,
      menu := [Submenu("File", [Item("Export…", ExportAll(), key := "Ctrl+E"), Line, Command(Quit)]),
               Submenu("Edit", [Command(Cut), Command(Copy), Command(Paste)])],
      tray := Some(Tray(icon, "Notes", [Item("Show", Show()), Command(Quit)])),
      closing := Hides)
```

`Ctrl` is Cmd on macOS. Each item has a task. What the page has to do it hears with `Tell`. An item with a `name` can be changed later: `Mark("export", enabled := false)`. `Command` is what every
program has, in the words of the system: `Undo`, `Redo`, `Cut`, `Copy`, `Paste`, `SelectAll`, `Minimize`, `FullScreen`, `Quit`.

`closing` is what happens when the user closes the window: `Closes`; `Hides`, and the tray brings it back; or `Asks(task)`, and it stays when the task ends in `false`.

| | Linux | Windows | macOS |
|---|---|---|---|
| menu | in the window | in the window | at the top of the screen |
| tray | needs `libayatana-appindicator3-1`, which most desktops have. A click opens the menu, `clicked` does nothing | yes | yes; `clicked` only without items |
| notification | the desktop | in the corner of the tray | under the name of the program, when it is an `.app` |

### When the window is closed

`Start` returns when the window is gone **and no call and no handler is running any more**, so the code after it can use and change what they used. Until then the program goes on without a window, as long as a
slow answer or a download takes. Two parameters shorten that, and without them nothing is cut:

```dafny
var closed := Shared.NewVariable(false);
var site := new Site(closed);
Start(options, calls, site := Some(site), closed := Some(closed), endsWithin := Some(1_000));
```

| | |
|---|---|
| `closed` | true once the window is gone, also when the web view ended by itself; `closing` is not asked then. A handler that takes long looks at it, `closed.Read()`, and ends. `Start` goes on as soon as all have ended |
| `endsWithin` | the milliseconds that they have from then on. If one still runs after that, **the program ends there**, in the middle of what it does. The exit code is 0, or 1 with a message when the web view ended by itself |

- The code after `Start` only runs when the user has closed the window, or the program `Quit`, and all have ended. It does not when the limit ends the program, nor when the web view ended by itself or no window could be shown: `Start` then says why and ends
  the program with 1. What must not be lost belongs into the handlers, or use `Window.Run`, which [returns](#windows-of-your-own) such a failure.
- Programs that a handler has started with `Plus.Process` live on when the limit ends this one. A handler that looks at `closed` can stop them, as `Process.RunUntil` does: give it 100 ms or more, since it looks every 20 ms.

## Windows of your own

`Start` is made of these, and a program can use them alone, with methods and a handler that is a class:

```dafny
var window := Desktop.New(Desktop.Options("Notes", width := 900, height := 600, data := "notes"));
var ended := window.Run(Desktop.Served(site));
```

### The page

| | |
|---|---|
| `Served(handler, path)` | a [handler](../../plus-http/src/Handling.md) answers: a `Site` of `Plus.Web`, [files](../../plus-http/src/Assets.md) of the program, your own. **There is no server and no open port**: `fetch("/notes")` in the page is a call of `Handle`, and no other program can make one |
| `At(url)` | a server that is there already. Scripts of that page get events, and nothing else of the program |

A handler gets `GET`, `POST`, ... with their bodies, forms, redirects to its own paths, as from a server. The origin is a secure one, so
`crypto.subtle`, modules, workers and `localStorage` work. It cannot do what needs a connection that stays: WebSockets, server-sent
events (use `Tell`), cookies, answers in pieces, byte ranges for long videos. For those run `Plus.Http.Server` and use `At`.

**Where a window goes** is decided by a function with a proof ([DesktopRules](DesktopRules.md)): its own pages and `origins` stay in it, a click on any other
`https:`, `http:` or `mailto:` link opens the browser, and the rest, such as a script that goes to another site or `file:`, does not happen.

#### Pages of other sites

Without `origins` there are none in the window, not even in a frame. A site in `origins` can be in a frame or in the whole window, and stays a stranger to the program:

- Its requests do not get to the handler, not even those for a picture or a script. The user can go back from it; on macOS and Windows a link of it can lead back too.
- A request has to say that it is from a page of the program where the web view does not know (Windows). So with `origins` do not send requests with `referrerPolicy: "no-referrer"`; a
  `Referrer-Policy` in an answer of yours is always `same-origin`.
- It gets no events, and cannot call the program: a call has a key that only the page of the program knows. While it fills the window, `Tell` does nothing, and `Evaluate` and `Graphics` answer `ScriptFailed`.
- It cannot read what the user copied. On Linux only pages of the program can, in windows without `origins`; elsewhere the web view asks the user.

On macOS only an unofficial part of WebKit (`_frame`) says who asks for a picture. It is used in windows with `origins` and in no others; `Run` returns `NoWebView` where it is
missing. The App Store may refuse a program for that.

An origin is written as browsers do, `https://example.com`; anything else ends `Run` with an error. With `At(url)` the page there is the program's own, and gets events and
questions wherever `origins` lets it go.

### The window

`Run` returns when the window is closed and no handler of it runs any more. The first call has to be on the first thread of the program, which is where `Main`
is; a handler can open more windows, each with its own `Run`. They close with the first one.

`Run` has `closed` and `endsWithin` [too](#when-the-window-is-closed). `closed` is about the window of this `Run`, and is true as well when this `Run` showed none, also because the window is open from another one. `endsWithin` only counts for the first window: the others wait for their handlers.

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
| `screen` | `Some((1920, 1080))`: `width` and `height` are right for a screen with so much room, without bars and docks, in the same units. On another one the window takes the same share of it ([Fitted](DesktopRules.md)), and never less than `minWidth` and `minHeight` |
| `data` | a name of the program. What the page stores is kept under it, in `DataFolder(name)`; without one it is gone when the program ends |
| `icon` | a PNG file. On macOS it is that of the dock |
| `origins` | other sites that can be shown in the window, see [above](#pages-of-other-sites) |
| `devTools` | the inspector, in the context menu |
| `gpu` | see below |
| `webgpu` | the page needs WebGPU, see below |

## The GPU

The page is drawn by the GPU, with WebGL and, where the web view has it, WebGPU, as in a browser. `gpu` says what to do when that is not wanted or goes wrong:

| | Linux | Windows | macOS |
|---|---|---|---|
| `Auto` | the choice of WebKitGTK; on NVIDIA's own driver without DMA-BUF, which leaves windows empty there ([WebKit 262607](https://bugs.webkit.org/show_bug.cgi?id=262607)); on a machine without any GPU it paints directly, which starts sooner there and takes 90 MB less; WebGL works all the same | the choice of WebView2 | the GPU |
| `Always` | also where WebKitGTK would not | also for drivers on its list of bad ones | the GPU |
| `Never` | the processor draws (not with NVIDIA's own driver, which has no such mode) | the processor draws | no effect: the GPU |
| WebGPU | with `webgpu := true`, in Chrome or Chromium: see below | yes | with the WebKit of macOS 26; not tried |

The first window decides for the program. `Graphics()` says what came out of it, so a program can choose something simpler:

```dafny
var graphics := window.Graphics();
// Graphics(webgl := "llvmpipe (LLVM 20.1.2, 256 bits)", webgpu := "")  and IsSoftware(): a machine without a GPU
```

On macOS WebKit says "Apple GPU" whatever draws, so `IsSoftware()` is only true there when it draws no WebGL at all.

This is about what the page draws. There is no module to use the GPU from Dafny itself.

### WebGPU on Linux

WebKitGTK has none. With `webgpu := true` a window on Linux is one of the Chrome, Chromium or Edge that the user has, without tabs and address, and with a profile of its own; without one of
them it is WebKitGTK all the same, and `Graphics()` says that there is no WebGPU. No port is open there either: the program talks to the browser over a pipe. What is different in such a window:

- no bar for the menu, though its keys work; `Hide` minimizes, and there is no smallest size;
- the title is that of the page, and closing is not asked for: `closing` is always `Closes`, unless the program does it;
- all such windows of a program are one browser.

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
- Not here: automatic updates, and items in the menu that the web view shows for a right click.
- Building is only for the system that you build on. [Installers](../../../tools/README.md#package) are not signed.
