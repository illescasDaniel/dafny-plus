# Changelog

## Unreleased

- **`dafny-plus build` takes a minute instead of 15 or more**: it proves your files and packages in folders of your own, and says which others it takes as proved. `--all` proves them too, as before.
- The skill `dafny-plus` for coding agents is shorter, has guides for services, pages and desktop programs, and knows the mistakes that agents made in trials.
- Repaired: `dafny-plus verify src/X.dfy` failed in a folder with a comma in its path.
- Repaired: a page did not build when it used `Result.GetOr`, or a variable whose name is a word of JavaScript.
- **Repaired, look at your program: plus-http** `Client` kept the cookies of answers and sent them with every later request to that host, also with those for another user. It keeps none now, and has the `Cookie` header that you give it: `Cookies.Jar()`.
- **Repaired, look at your program: plus-db** `Column.Increase(n)` added whole units to a column of `JsonOf(Decimals(2))` in SQLite and MySQL, 1.00 instead of 0.01. It is now only for columns with integers, and does not compile for others.
- Repaired: `derive` wrote a proof that could take longer than the time limit for a datatype with ten fields and defaults; a field with the name of its datatype did not compile. Two fields with one name in JSON are refused.
- **Repaired, look at your program: plus-sys** `Decompress` and `Archive` took a `.gz` that was cut off inside repeated data for complete, and gave the part that was there. Also a `Failure` now, where there was a wrong `Success`:
  a zip whose list is cut off; a tar with names that are not UTF-8, or with files of GNU `tar --sparse`; `Files.Below` when there is a folder that it may not look into (`Files.Reachable`, new, goes on and says which); a misspelled name in a list of objects in `Settings`.
- **Repaired, look at your program: plus-core** in `Glob`, a `\` inside `[ ]` takes the next character as it stands, as it does elsewhere. The message of `Toml` for a value without quotes does not repeat the value, which may be a password.
- **Repaired, look at your program: plus-http** `Client` gave the first half of a compressed answer as the whole when the connection was lost in the middle. It is a `ConnectionFailed` now, also for servers that
  leave out the end of a gzip body, which curl accepts. `Accept-Encoding` is sent as you give it. C# of your own in the same program that reads compressed data with .NET
  finds such ends as well: `System.IO.Compression.UseStrictValidation` is on.
- Repaired: **plus-db** one job that the database refuses to delete or to write down, since another table refers to it or for a `CHECK` of your own, stopped all the others for good.
- **plus-core**: `Decimals(2)` says "at most 2 decimals" in the `description` of OpenAPI and MCP, where people and models read it.
- Repaired: **plus-http** `Outgoing.Finish` said "no connection" when a server refused a large body in the middle; it gives the answer that says why.
- Repaired: **plus-sys** `Process.Talk` left a few handles open for each program. **plus-sqlite**: a change past 64 bits is `OutOfRange`, as in the other databases.
  **plus-http**: a body of more than 1 MB with a `Content-Length` of your own waits for the server's word as well.
- Repaired: **plus-ui**. The page lost a change, or told the wrong element, when a field disappeared while somebody was in it; a row that moved lost the focus; a slider ignored a `max`, `min` or `step` after its value;
  dividing a negative number near -2^53 gave a fraction; `.Class` on `foreignObject` stopped the page; thousands of tasks in `All`, or of items in an answer, were slow or too much; `use.path` was written in another way after going back;
  `HTTPS://` in capitals was no safe address.
- **plus-core**: `Url.Resolve(url, "../b?x=2")`, where a reference leads (RFC 3986), and `Url.Link(page, href)`, the same for links in pages of others, with what browsers forgive. Proved: the result is a valid URL without `.` and `..`, and
  a whole URL without these leads to itself.
- **plus-regex**, a new package: regular expressions with groups, names, `*?`, `\b` and `(?i)`. Proved: what is found is the first match that the pattern means. One search takes time in proportion to the text, whatever the pattern.
- **plus-formats**, a new package: `Yaml`, `Xml`, `Markdown`, `Dom` and `SafeHtml`. XML is proved to be read back as it was written, and HTML from Markdown to be safe, whoever wrote the text.
  `Dom` reads HTML as browsers do and finds things with CSS selectors; `SafeHtml` leaves of the HTML of others only what you allow, proved for what a browser reads in the result. All are functions, so endpoints and pages can call them.
- **plus-crypto**, a new package: `Passwords`, `Sealed` (AES-256-GCM without nonces to choose), `Signatures` (ES256, RS256), `Jwt`, and `Codes` of authenticator apps. Proved: a token that is accepted was signed by one of your keys and keeps all rules.
- **plus-mail**, a new package: `Mail` with HTML and files, and `Smtp`. Proved: no text becomes a header, another part, a command or the end of the message.
- **plus-db**: `Jobs`, work for later in a table, added in the same transaction as the rest, with schedules, and done again when it fails or a program ends in the middle.
- **plus-core**: `Base64`, and `Cron` for schedules in any time zone. **plus-sys**: `Tcp`, connections with or without TLS.
- **plus-redis**, a new package: Redis and Valkey. Values with a time to live, typed values, counters, limits, locks, messages, and every other command. Without a library, and 100,000 commands in a tenth of a second.
- **plus-mongo**, a new package: MongoDB with typed places, `Books.Where(Year.Below(1900))`, changes, cursors, indexes and transactions. Proved: a text of a user never becomes an operator.
- **plus-s3**, a new package: S3 and what speaks like it. Objects, files up to 5 GB, lists, and links for browsers. `Aws` signs requests; proved: a signature is for one request.
- **plus-http**: `Client.Options` has `most`, a limit for what an answer takes in memory after it is decompressed, and `decompress := false` for the bytes as they were sent.
- **plus-sys**: `Parallel`, a function on all cores with the same result, and tasks with effects, many at once or one beside the rest; `Files.DeleteFolder`, `MakeTemporary` and `Describe`.
- `scripts/check-compiled.py` finds, in the C# that Dafny makes, functions that lose a part of their result (a bug of Dafny 4.11) and recursion that is no loop.
- **plus-core**: `Toml`, TOML 1.1, read and written, also as your own datatypes.
- **plus-sys**: `Settings`, your own datatype from a file, the environment and the command line; `Log`, lines with levels and values, for people or as JSON; `Terminal`, colours, tables, progress and questions;
  `Archive`, zip, tar.gz and tar, safe with archives of strangers; `Zones`, time zones by name; `Caches`; `Retry`; `Files.Below("src", "**/*.dfy")`, `About`, `SetModified` and `SetExecutable`.
- **plus-core**: `Zone`, `Tar`, `Glob` and `Cache`, the pure parts of these.
- **plus-web**, **plus-http-server**: `App(..., log := Some(log))` and `Logged(next, Some(log))` write the log of requests with `Plus.Log`.
- **plus-ui**: `Script("count", input, value, output)` runs a function in JavaScript that is part of the page, `scripts.count = ...`, also in a window of plus-desktop, where `Call` asks the program.
  **plus-ui-test**: `ScriptAnswers`, `ScriptRefuses` and `Ran` for it.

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
