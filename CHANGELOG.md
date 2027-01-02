# Changelog

## Unreleased

- **plus-sys** `Files`: `OpenNew`, `MoveNew` and `Copy` never replace what is there, and a move on one disk is a single step. `Pump` copies in pieces that do not go through Dafny, as fast as `cp`, for progress and for copies that can be stopped.
  `Size`, `FreeSpace`, `RealPath`, `CanWriteTo`, and `Measure`, which counts the files below a folder and their bytes.
- **plus-sys** `Files.IsFull(error)`: a full disk, or a quota that is reached, is told from other failures. The message of the `Other` is now `Files.NoRoom`, not the one of the system.
- **plus-sys** `Archive.CreateZip` and `AddEntry`: a zip that is written piece by piece, of any size.
- **plus-sys** `Shared.Cell.WaitUntil` waits for a value without asking again and again, and `Shared.NewLock` is for effects that only one thread may do at a time.
- **plus-sys** `Hash.SameText` compares a secret text with a guess, and tells nothing by the time it takes. `Tcp.LanAddress` is where others in the network find this machine.
- **plus-http-server** `Transfer.ServeFile` answers `Range` with the part that was asked for, and `If-None-Match` with 304: a download that broke off goes on, and a video starts in the middle. The rules alone are in the new `Plus.Http.Ranges` (plus-http).
- **plus-http-server** `SendFile` is about four times as fast, as the file no longer comes into the program: `Stream.SendFrom`. Large uploads are faster too, as the search for the end of a part looks only at some of the bytes.
- **plus-http-server** `Middleware.Gate`, with `Gated` before the ordinary handler and `AllBehind` before the live ones: one check, such as a login, that no stream or WebSocket gets around, and headers for all answers.
- **plus-http-server** `FormReader.Open` has `mostParts`, for uploads of more than 1000 files in one form. Too many are now answered with 413, and no longer with 400.
- **plus-formats** has `Plus.Qr`: QR codes of all sizes, as modules or SVG. **plus-crypto** has `Plus.Scrypt`.

## 0.5.0, 2027-01-02

- **plus-desktop** `Start` and `Window.Run` have `closed` and `endsWithin`, for calls and handlers that still run when the window is closed: until now the program went on without a window for as long as the slowest took. `closed` is a `Shared.Variable<bool>` that
  becomes true when the window is gone, so that a handler can end; and with `endsWithin := Some(1_000)` the program ends a second after that, whatever still runs. Without them it still waits for all of them. New projects from the desktop templates have the limit;
  add it to the `Start` of yours.
- **plus-sys** `Process.RunUntil` is `Run` until a `Shared.Variable<bool>` is true, as for a handler whose window is closed: then the program ends, and those that it started. `Work.WaitFor(milliseconds)` waits for a launched program, but not forever.
- **plus-sys** `Work.Stop` at the moment when a program had ended by itself could give `Stopped` although all of its output was there. It gives the output. And `Wait` after it no longer waits for a program that may not be ended, as with `sudo`; the same goes for `mostOutput`.
- **`dafny-plus verify --users FILE`** proves the files that need this one as well, and those that need these: a change can break their proofs. `verify FILE` now says at the end which files it has not proved again.
- **`dafny-plus verify --seeds 5`** finds proofs that pass only by luck: it proves everything, or the files that you name, five times with other random numbers for the solver, and says which proofs failed at least once and which are slow.
  Exit code 1 when one failed, 2 when it could not prove, as with a type that is wrong.
- **`DAFNY_PLUS_PROOFS=2`** in the environment: no more than two `verify` or `build` of yours prove at the same time, and the others wait. Without it there is no limit, as before.
- **`dafny-plus verify FILE` and `test FILE`** do not read files with code outside of modules any more when all that is needed is in modules, which cannot use that code.
- **Nearest names.** After an error about a name that is not there, dafny-plus says what it may be: `Text has no ToLower. Nearest: Text.ToLowerAscii, Text.ToLowerAsciiChar`, with the page that has all names when there is one, or ``Path is not imported: `import Plus.Path` ``.
  With nothing near it says nothing.
- **A note about long lists in functions.** `verify` and `build` say where a function makes a list, set or map of 16 or more fixed values again at each call. A `const` is made once, and the note goes away.
- **Pipe is broken**, as Dafny says when the system has stopped the solver, comes with what it means: most likely too little memory, and no error in your code.
- **plus-ui-test**, in a browser: `WindowIs(360, 620)`, `PrefersDark`, `PrefersLight` and `InTimeZone("Pacific/Auckland")`, and the check `HasStyle("#total", "color", "rgb(0, 0, 0)")`. A check of your own can ask for styles with the new last
  field of `Check`, `styles`. It can be left out when you make one, but a `match` with all fields, `case Check(words, what, needsBrowser, problems)`, needs one more.
  A `match` over all of `Plus.PageStage.Act` has three new cases, and a class of your own that extends `Stage` a parameter more for `See`.

## 0.4.1, 2027-01-02

**If you have a desktop program for Linux, build it again.**

- **plus-desktop** opened links with an `xdg-open` from the folder that the program was started in, or from its own, when there was one: so whoever could put a file there, as in a folder of downloads, could run a program with a click on a link.
  Now only the one of `PATH` is used. Windows and macOS were not affected.

## 0.4.0, 2027-01-02

What a whole desktop program needed that was written anew in Dafny: three new packages, files in parts, programs that can be stopped, and a tool that looks only at what a file needs.

**Look at your program**: a `match` on `Process.Error` with all cases needs two more, `TooMuchOutput` and `Stopped`. `dafny-plus test` fails when no test has run.

- **plus-unicode**, a new package: `Nfc` and `Nfd`, `Fold` and `SameFold`, `Lower`, and what a character is (`IsMark`, `IsPunctuation`, `IsLetter` ...), for all scripts, as Unicode 17.0 and Go 1.27 have it. Proved: both normal forms of a text say the same,
  making them twice changes nothing, and no mark is lost. The tables were compared with Go for every character. For programs and pages.
- **plus-stardict**, a new package: dictionaries in the format of StarDict, searched where they are on the disk, with a test of yours: two million words and synonyms in a tenth of a second, an article in less than a millisecond. Also `.dict.dz`, and the formats as functions, to write one.
  Proved: a search finds exactly the words that its test takes, and what is written is read back.
- **plus-zstd**, a new package: Zstandard, `.zst` files in memory and in pieces, with a limit for what comes out and for the memory that a file can ask for.
- **plus-sys** `Files.Replace(path, bytes)` writes a file as a whole: whoever reads it finds the old one or the new one. `Files.WriteNew` makes one only when there is none, for its owner alone. `Files.OpenParts` reads any part of a file, by several threads at once.
- **plus-sys** `Files.CreatePrivate` makes a folder, with those that it is in, so that only their owner can look into what is new.
- **plus-sys** `Archive.ExtractSome` takes single files out of a `.tar` of any size while it is read, also compressed, with `Compress.Open` or `Zstd.Open`. `Compress.Inflate` is for DEFLATE alone.
- **plus-sys** `Process`: `mostOutput` is a limit for what a program writes, `without` leaves variables such as keys out of its environment, and `Launch` starts one that can be stopped, as in a search while somebody types.
- **plus-sys** `Env.PlacesOf("notes")` says where a program keeps its data and its cache on Linux, macOS and Windows, and `Env.RunsOn` which of them it is.
- **plus-sys** `Parallel`: `Running.WaitFor(milliseconds)` waits for a task beside the rest, but not forever.
- **plus-sys** `Compress.Open` refuses a file with nothing in it, as a failed download leaves it, and `PartReader.ReadAt` says so when a part is too large for memory.
- **plus-core** `Checks.Equal(found, wanted)`: an `expect` for tests that says both values.
- **plus-formats** `Xml.Walk` goes through a page or a document from its start to its end with what is known so far, for what depends on the order of things.
- **plus-ui-test** `ScriptWaits("play")`: a function in JavaScript that has not answered yet, until `ToAnswerScript`.
- **`dafny-plus verify FILE` and `test FILE`** read this file and what it needs, and not the whole project. So they work while another file is unfinished, and `verify tests/X.dfy` and `test tests/X.dfy` know the other modules of the tests.
  `test` knows the NuGet packages of externs, as `build` does, and fails when no test has run, as with a name that is misspelled in `-- --methods-to-test`. When a word of Dafny is used as a name, they say which word, and where a `...Schema` comes from that nobody knows.
- **`[app]` in `lemmata.toml`** has `recommends`: packages of Debian that the program is better with, and runs without.
- **plus-desktop** `Options` has `screen`: the window takes the same share of every screen as it has of that one.
- **plus-sys** `Files.Below` and `Reachable` on Windows left out the files of a folder with a name that ends in a dot, or gave those of the folder without the dot; with `C:` for the
  folder that this disk stands for, they looked for its folders at the top of the disk; and below a `\\.\` path of more than 260 characters they found nothing. None of it was an error.

## 0.3.0, 2027-01-01

Seven new packages, builds in a minute, and what a bug hunt through all packages found.

### Look at your program

What gives another result than in 0.2.0.

- **plus-http** `Client` kept the cookies of answers and sent them with every later request to that host, also with those for another user. It keeps none now, and has the `Cookie` header that you give it: `Cookies.Jar()`.
- **plus-db** `Column.Increase(n)` added whole units to a column of `JsonOf(Decimals(2))` in SQLite and MySQL, 1.00 instead of 0.01. It is now only for columns with integers, and does not compile for others.
- **plus-sys** `Decompress` took a `.gz` that was cut off inside repeated data for complete, and gave the part that was there. It is a `Failure` now.
- **plus-http** `Client` gave the first half of a compressed answer as the whole when the connection was lost in the middle. It is a `ConnectionFailed` now, also for servers that
  leave out the end of a gzip body, which curl accepts. `Accept-Encoding` is sent as you give it. C# of your own in the same program that reads compressed data with .NET
  finds such ends as well: `System.IO.Compression.UseStrictValidation` is on.

### New packages

- **plus-regex**: regular expressions with groups, names, `*?`, `\b` and `(?i)`. Proved: what is found is the first match that the pattern means. One search takes time in proportion to the text, whatever the pattern.
- **plus-formats**: `Yaml`, `Xml`, `Markdown`, `Dom` and `SafeHtml`. XML is proved to be read back as it was written, and HTML from Markdown to be safe, whoever wrote the text.
  `Dom` reads HTML as browsers do and finds things with CSS selectors; `SafeHtml` leaves of the HTML of others only what you allow, proved for what a browser reads in the result. All are functions, so endpoints and pages can call them.
- **plus-crypto**: `Passwords`, `Sealed` (AES-256-GCM without nonces to choose), `Signatures` (ES256, RS256), `Jwt`, and `Codes` of authenticator apps. Proved: a token that is accepted was signed by one of your keys and keeps all rules.
- **plus-mail**: `Mail` with HTML and files, and `Smtp`. Proved: no text becomes a header, another part, a command or the end of the message.
- **plus-redis**: Redis and Valkey. Values with a time to live, typed values, counters, limits, locks, messages, and every other command. Without a library, and 100,000 commands in a tenth of a second.
- **plus-mongo**: MongoDB with typed places, `Books.Where(Year.Below(1900))`, changes, cursors, indexes and transactions. Proved: a text of a user never becomes an operator.
- **plus-s3**: S3 and what speaks like it. Objects, files up to 5 GB, lists, and links for browsers. `Aws` signs requests; proved: a signature is for one request.

### New

- **`dafny-plus build` takes a minute instead of 15 or more**: it proves your files and packages in folders of your own, and says which others it takes as proved. `--all` proves them too, as before.
- The skill `dafny-plus` for coding agents is shorter, has guides for services, pages and desktop programs, and knows the mistakes that agents made in trials.
- **plus-core**: `Decimals(2)` says "at most 2 decimals" in the `description` of OpenAPI and MCP, where people and models read it.
- **plus-core**: `Url.Resolve(url, "../b?x=2")`, where a reference leads (RFC 3986), and `Url.Link(page, href)`, the same for links in pages of others, with what browsers forgive. Proved: the result is a valid URL without `.` and `..`, and
  a whole URL without these leads to itself.
- **plus-db**: `Jobs`, work for later in a table, added in the same transaction as the rest, with schedules, and done again when it fails or a program ends in the middle.
- **plus-core**: `Base64`, and `Cron` for schedules in any time zone. **plus-sys**: `Tcp`, connections with or without TLS.
- **plus-http**: `Client.Options` has `most`, a limit for what an answer takes in memory after it is decompressed, and `decompress := false` for the bytes as they were sent.
- **plus-sys**: `Parallel`, a function on all cores with the same result, and tasks with effects, many at once or one beside the rest; `Files.DeleteFolder`, `MakeTemporary` and `Describe`.
- `scripts/check-compiled.py` finds, in the C# that Dafny makes, functions that lose a part of their result (a bug of Dafny 4.11) and recursion that is no loop.
- **plus-core**: `Toml`, TOML 1.1, read and written, also as your own datatypes.
- **plus-sys**: `Settings`, your own datatype from a file, the environment and the command line; `Log`, lines with levels and values, for people or as JSON; `Terminal`, colours, tables, progress and questions;
  `Archive`, zip, tar.gz and tar, safe with archives of strangers; `Zones`, time zones by name; `Caches`; `Retry`; `Files.Below("src", "**/*.dfy")`, and `Reachable`, which goes on where it may not look into a folder; `About`, `SetModified` and `SetExecutable`.
- **plus-core**: `Zone`, `Tar`, `Glob` and `Cache`, the pure parts of these.
- **plus-web**, **plus-http-server**: `App(..., log := Some(log))` and `Logged(next, Some(log))` write the log of requests with `Plus.Log`.
- **plus-ui**: `Script("count", input, value, output)` runs a function in JavaScript that is part of the page, `scripts.count = ...`, also in a window of plus-desktop, where `Call` asks the program.
  **plus-ui-test**: `ScriptAnswers`, `ScriptRefuses` and `Ran` for it.

### Repaired

- A proof in **plus-core** did not pass every time. Where it failed, the package did not install.
- `dafny-plus verify src/X.dfy` failed in a folder with a comma in its path.
- A page did not build when it used `Result.GetOr`, or a variable whose name is a word of JavaScript.
- `derive` wrote a proof that could take longer than the time limit for a datatype with ten fields and defaults; a field with the name of its datatype did not compile. Two fields with one name in JSON are refused.
- **plus-http** `Outgoing.Finish` said "no connection" when a server refused a large body in the middle; it gives the answer that says why.
- **plus-sys** `Process.Talk` left a few handles open for each program. **plus-sqlite**: a change past 64 bits is `OutOfRange`, as in the other databases.
  **plus-http**: a body of more than 1 MB with a `Content-Length` of your own waits for the server's word as well.
- **plus-ui**: the page lost a change, or told the wrong element, when a field disappeared while somebody was in it; a row that moved lost the focus; a slider ignored a `max`, `min` or `step` after its value;
  dividing a negative number near -2^53 gave a fraction; `.Class` on `foreignObject` stopped the page; thousands of tasks in `All`, or of items in an answer, were slow or too much; `use.path` was written in another way after going back;
  `HTTPS://` in capitals was no safe address.

## 0.2.0, 2026-12-31

- **plus-desktop**, a new package: windows with a page in the web view of the system (WebKitGTK, WKWebView, WebView2), without a port. The page calls functions, `await dafny.greet("Ana")`, and a
  function returns a `Task`: what it wants done, as a value, so it can be proved and tested without a window. Dialogs, files, events, menus, an icon in the tray, notifications, a question before a window
  closes, more windows, a site of plus-web behind the page, and a choice for the GPU with a report of what draws. WebGPU on Linux through an installed Chrome or Chromium.
- **plus-ui**, a new package: web pages as functions with hooks, `use.State("count", 0)`, that return HTML and CSS as values. Requests, timers, pages, saved state and forms. Proved: the
  page always shows the view of its state, and no text becomes code. About as fast as Svelte, faster than React, Vue and Preact, and a little slower than Solid: see the benchmarks.
- **plus-test**, a new package: tests of services as given, when, then. A scenario is a function with `{:scenario}`, runs once for each of its `{:cases ...}`, and is tried in the program or against an address, as one method
  with `{:site}` says. A failure names the place in the answer that differs. `Explore` asks hundreds of things that the endpoints allow or refuse, and finds answers that the API does not describe. `dafny-plus test` writes the test methods.
- **plus-ui-test**, a new package: tests of pages as given, when, then, `.When(Click("Add")).Then(Shows("1 of 1 left"))`. They run in milliseconds without a browser, and the same ones in Chromium, Firefox or WebKit with
  `dafny-plus test --browser NAME`, which needs Playwright. Things are found by label, words, role or id; servers, the desktop program and the clock do what the scenario says.
- **plus-sys**: `Process.Talk`, for a program that answers line by line.
- **dafny-plus**: `{:call}` on a function writes what a page needs to call it. `[embed]` in `lemmata.toml` puts a folder into the executable, also one that Vite and others make; the page gets the types of
  its calls in TypeScript. `dev` shows a page as you write it. `package` makes a `.deb`, a `.dmg` or an `.msi`. `build --source FOLDER` writes the C# project, to compile it on another system.
- **dafny-plus** for pages: `[page]` in `lemmata.toml`, `build` to one `index.html`, and `dev`, which shows the page again after each change, with what Dafny says about mistakes. All commands read only the part of Dafny's
  standard library that a program uses: `verify` and `test` take about half the time.
- Desktop programs whose page is in Dafny too: `[page]` next to a `Main`, and `derive` writes the calls for the page. `examples/jars` is one.
- **plus-desktop**: `IsThere`. **plus-ui**: `Today`; `Link` and `Go` understand `../notes`.
- **plus-core**: `Schema.OfBytes` reads values from the bytes of JSON without a text or a JSON value in between, 2.7 times as fast, and proved to give what the text gives. Services, clients and
  windows use it. `TypeScript`, the types of a schema.
- **plus-http**: `Handling.Handler`, the trait of what answers requests, for servers and windows (`Server.Handler` is still there), and `Assets`, the files of a page.
- **plus-sys**: `Process.Begin`, a program that runs next to yours.
- Templates `page`, `desktop` (TypeScript) and `desktop-react`. Example: Stargazer, a logbook for the night sky.
- Benchmarks of windows, next to Wails, Tauri, Electron and pywebview, and of pages, next to React, Svelte, Vue, Preact and Solid.

## 0.1.0, 2026-12-29

The first release, on GitHub only.

- **plus-core**: Text, Format, Parse, Json, Schema, Plain, Rows, Commands, Csv, Url, Date, Sort, Path, Utf8, Hex, JsonBytes, Buffers. Pure.
- **plus-sys**: Console, Files, Env, Clock, Process, Random, Hash, Compress, Shared.
- **plus-http**: Message, Client (with streams), JsonClient, Router, WebSocket, Events, Forms, Cookies, Origins.
- **plus-http-server**: Server (HTTP, HTTPS, streams, WebSockets), Middleware, Sessions, RateLimit, Compression, Transfer.
- **plus-web**: Web and Logins: endpoints that call your functions, users, one transaction for each request.
- **plus-rest**: Rest, Actions, RestServer, OpenApi, and Mcp: endpoints as tools for language models.
- **plus-db** with **plus-sqlite**, **plus-postgres**, **plus-mysql**: tables, queries, sums and groups, plans, rows as a
  stream, long lists part by part at the same speed anywhere in them, transactions, migrations.
- **dafny-plus**, a .NET tool for projects: `derive` writes JSON schemas, tables and changes of rows from annotated datatypes, with their proofs; `verify` and `test` are
  quick rounds without proving the packages again; `build` makes one native executable, 1.6 times as fast as from the C# that Dafny writes, also several at a time.
- Benchmarks of every function, and of the same programs in C#, Go, Node and Python.
- Tested from the outside in eight areas, as a user would; PLAN.md, phase 8, has what came out.
- Examples, from `split-bill`, a service with its client in two files, to a task list with accounts.
- Templates `program` and `service`, `scripts/new-project.sh` and skills for coding agents.
- Dafny 4.11.0, .NET 8, Linux x64.
