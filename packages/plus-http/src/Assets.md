# Plus.Http.Assets

The files of a page as part of the program. Externs in `AssetsExterns.cs`.

```dafny
var files :- Assets.Load("web");              // map<string, seq<uint8>>: "index.html", "css/app.css", ...
var page := new Assets.Folder(files, Some(api));
```

```toml
# lemmata.toml
[embed]
folder = "web"
```

With `[embed]`, `dafny-plus build` puts the files of that folder into the executable, and `Load("web")` gives those. Without it, or with `dafny run` and
`lem test`, it reads the folder of that name, beginning at the current one. The files are read once: a change needs a new start.

| | |
|---|---|
| `Load(folder)` | all files of the folder and of those in it. An error is a text: it is about the program, not about its users |
| `new Folder(files, next)` | a handler: a `GET` or `HEAD` for a file gets it, everything else goes to `next`, or is a 404 without one |
| `Answer(files, request)` | the same as a function, without `next` |
| `NameOf(request)` | `/` is `index.html`, `/help/` is `help/index.html`, `/css/a%20b.css` is `css/a b.css` |
| `TypeOf(name)` | the `Content-Type`, by the end of the name; `application/octet-stream` for those it does not know |

Proved: an answer has the bytes of one of `files`, so no path, however it is written, leads to another file of the machine.

Answers have `Cache-Control: no-cache` and `X-Content-Type-Options: nosniff`. There are no ETags and no byte ranges: for large files and videos
use `Plus.Http.Transfer` of plus-http-server.
