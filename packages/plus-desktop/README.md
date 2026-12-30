<p align="center"><img src="../../assets/icon.svg" alt="dafny-plus icon" width="64" height="64"></p>

<h1 align="center">plus-desktop</h1>

<p align="center"><b>Desktop programs with a web page as their window, in one small executable.</b></p>

<p align="center">
  <img alt="Dafny with C# externs" src="https://img.shields.io/badge/Dafny-with%20C%23%20externs-c9552a">
  <img alt="Needs plus-http, plus-sys, plus-core" src="https://img.shields.io/badge/needs-plus--http%2C%20plus--sys%2C%20plus--core-4d6b65">
  <img alt="Tested on Linux, Windows and macOS" src="https://img.shields.io/badge/tested%20on-Linux%2C%20Windows%2C%20macOS-4d6b65">
</p>

<p align="center"><img src="../../assets/plus-desktop.svg" alt="The page in the web view of the system asks a handler with fetch, inside the same program and without a port; the program tells the page events, and opens dialogs and windows." width="880"></p>

Like [Wails](https://wails.io), [Tauri](https://tauri.app) or [pywebview](https://pywebview.flowrl.com): the page is HTML, drawn by the web view that the system already has, with its GPU. The
rest is Dafny. This is a whole program:

```dafny
module Hello {
  import opened Plus.Desktop

  function Greet(name: string): Task<string> {
    if name == "" then Stop("Who are you?") else Done("Hello " + name)
  }

  method Main() decreases * {
    Start(Options("Hello", width := 480, height := 320), [Call("greet", Strings(), Strings(), Greet)]);
  }
}
```

```html
<!doctype html>
<form><input placeholder="Your name"></form>
<h1></h1>
<script type="module">
  document.querySelector("form").onsubmit = async event => {
    event.preventDefault();
    document.querySelector("h1").textContent = await dafny.greet(document.querySelector("input").value).catch(error => error.message);
  };
</script>
```

The page is `web/index.html`, and with `[embed]` and `folder = "web"` in `lemmata.toml` it is inside of the program: one file of 5.2 MB. A function changes nothing: it returns what it wants done, a
`Task`, such as to ask for a file and write it. So it can be proved, and tested without a window.

**With React or TypeScript,** which gets the types of your functions:

```bash
scripts/new-project.sh desktop-react ~/notes && cd ~/notes && dafny-plus dev
```

The page can be in Dafny too: [jars](../../examples/jars/README.md), with [plus-ui](../plus-ui/README.md), has nothing else in it.

A service of [plus-web](../plus-web/README.md) with a database becomes a desktop program too: `site := Some(site)`. [Stargazer](../../examples/stargazer) does that, and has a menu, an icon in the tray,
dialogs and a second window:

<p align="center"><img src="../../assets/stargazer.webp" alt="Stargazer: a night sky drawn with WebGL, with marks where something was seen, and the logbook next to it." width="880"></p>

## Modules

| | |
|---|---|
| [Desktop](src/Desktop.md) | calls and tasks, menus, tray, notifications, dialogs, windows, the GPU |
| [DesktopRules](src/DesktopRules.md) | where a window may go, as functions with proofs |

## Why it is like this

- **No port.** The page talks to the program inside of the web view, so there is nothing that other programs or sites could connect to.
- **Functions that return tasks.** What a call may do is a value, so a proof can say that it only ever writes to the file that the user chose (`AsksOnly`).
- **HTTP works too.** Handlers, routers and tests of the other packages are used as they are, with `fetch` in the page.
- **The window stays with your pages.** Proved: a link to anywhere else opens the browser, and a script cannot take the window there.
- **Nothing to ship but the program:** no Chromium and no .NET; `dafny-plus package` makes the installer. The price: three engines, so try the page on each.
- **Quick:** a window with its first answer in 250 ms, and a call in 0.26 ms, before Wails and Tauri; Electron is quicker still, and 286 MB. [All numbers](../../docs/benchmarks.md), also those where others are ahead.
- **The GPU is a choice and an answer.** `gpu` asks for it, `Graphics()` tells what was got.

[The decision](../../docs/decisions/desktop.md) has what else was considered. Every change opens real windows on Linux, Windows and macOS in CI; machines there have no
GPU, or a virtual one.

---

Part of [dafny-plus](../../README.md) · [What is proved and what is trusted](../../docs/proofs-and-trust.md) · [All documents](../../docs/INDEX.md)
