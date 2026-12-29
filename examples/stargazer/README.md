# Stargazer

A logbook for the night sky, as a desktop program. Drag the sky, click where you saw something, and write it down.

<p align="center"><img src="../../assets/stargazer.webp" alt="Stargazer: a night sky drawn with WebGL, with marks where something was seen, and the logbook next to it." width="880"></p>

```bash
scripts/dafny-plus.sh build examples/stargazer
```

```bash
examples/stargazer/bin/stargazer
```

On Linux it needs `libwebkit2gtk-4.1-0`. `stargazer never` draws without the GPU; `DATABASE=other.db stargazer` uses another file.

| In | |
|---|---|
| [Model.dfy](src/Model.dfy), [Log.dfy](src/Log.dfy) | an observation, its table and its endpoints: the same as in a web service |
| [Desk.dfy](src/Desk.dfy) | what only a program can do: dialogs, files, windows, full screen, telling the page that something changed |
| [Main.dfy](src/Main.dfy) | puts database, site, files and window together |
| [web](web) | the page: no framework, and 9000 stars in WebGL |

It uses all of [plus-desktop](../../packages/plus-desktop/README.md):

| You | It |
|---|---|
| write something down | `fetch` to a site of `Plus.Web`, SQLite in the folder of the program, `Tell` to all windows, `SetTitle` |
| "Open" in the logbook | a second window, which closes itself |
| import text files | `ChooseFiles`, `Files.ReadText`, and `Evaluate` to ask where you are looking |
| save a picture, save all as JSON | `ChooseNewFile` with bytes from the page; `<a download>` |
| "Fill the screen" | `Reshape` |
| "How directions work" | a link to another site: it opens in the browser |
| look at the bottom right | `Graphics`: whether a GPU draws, and how often |
| start it again | `data`: the sky is where you left it |
