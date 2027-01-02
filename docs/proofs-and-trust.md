---
id: DOC-005
title: What is proved and what is trusted
summary: The guarantees of each package with the lemmas behind them, every extern contract that is taken on trust ({:axiom}), what is only tested, and what is not claimed at all
type: reference
status: current
updated: 2027-01-02
verified: 2027-01-01 58d6abb
covers: [packages/plus-core/src/Toml.dfy, packages/plus-regex/src, packages/plus-formats/src, packages/plus-unicode/src, packages/plus-crypto/src, packages/plus-mail/src, packages/plus-db/src/Jobs.dfy, packages/plus-mongo/src, packages/plus-s3/src, packages/plus-redis/src, packages/plus-stardict/src, packages/plus-zstd/src, packages/*/src/*Externs.cs, packages/plus-ui/src, tools/dafny-plus/src/Script.dfy, packages/plus-sys/src, packages/plus-db/src/Sql.dfy, packages/plus-rest/src/RestServer.dfy, packages/plus-desktop/src]
related: [DOC-004, DOC-008, DOC-009, DOC-010, DOC-011, DOC-014, DOC-015]
supersedes:
superseded_by:
---

# What is proved and what is trusted

What you can rely on, and what that rests on. Read it before you trust one of these packages with something important.

## Proved by Dafny

For everything: no index out of bounds, no division by zero, no missing case, every precondition kept, and that functions end.

| Area | Guarantee | Lemmas |
|---|---|---|
| JSON | `Parse(Write(v)) == Success(v)`, up to 512 levels and 1000 digits | in [Json](../packages/plus-core/src/Json.md) |
| Schemas | what is written is read back, and what is read follows the rules | `Correct(schema)`, `Object1IsCorrect` ..., `UnionIsCorrect` |
| CSV, URLs, dates, hex, UTF-8, numbers | each reads back what it writes | `ParseWrite`, `ParseInt`, ... |
| TOML, YAML | no object has a name twice, and a value is put where its key says (TOML) | `HasDistinctNames`, `Change` |
| XML | what is written is read back, so no text can become a tag | `Xml.ParseWrite` |
| Markdown | whatever the text is, its HTML is read as exactly the tree that was made, which has only harmless elements and links | `Markdown.Safe` |
| CSS selectors | exactly the elements that a selector describes are found, in the order of the page | `Dom.Find`, `Selectors.Found` |
| HTML made safe | as a browser cuts the result into tags and texts, there are only elements and attributes that the rules allow, each tag has its end, and read again it is the same tree | `SafeHtml.Clean`, `HtmlWrite.WritesTokens` |
| Regular expressions | a match is the first one that the pattern means, with its groups; the pieces between matches are the text | `FoundIsRight`, `SplitIsRight`, `ReplaceItself` |
| Unicode | both normal forms say the same, and the second time changes nothing; marks are put in order, none is lost, and those of one class stay in theirs | `Unicode.NfcKeepsMeaning`, `NfcTwice`, `NfdIsOrdered`, `NfdIsStable` |
| Rows of CSV, command lines | rows are read back as they were written, when text can say the values; a command follows its rules | `Rows.ReadWrite`, `Commands.ReadHolds` |
| Archives | what is written is read back (tar), and no name leads out of the folder; single files taken out of a `.tar` while it is read are those that `Read` finds | `Tar.ReadWrite`, `Tar.IsSafe`, `Tar.FollowsToTheEnd` |
| Dictionaries | an index and an article are read as they were written; a search finds exactly the words that its test takes, and those with such a synonym; what is read out of a compressed file is the piece that was asked for | `StarDictFormat.ReadWrite`, `ArticleBack`, `StarDict.Find`, `Dictzip.PartIsRight` |
| Time zones | the instants found are all at which clocks show a time | `Zone.InstantsAreAll` |
| Schedules | the next time is a time of the schedule, and there is none in between | `Cron.Next` |
| Base64 | read back as it was written, and each value has one text | `Base64.ReadWrite` |
| Patterns for paths | a pattern fits exactly what its definition says | `Glob.Means` |
| Caches | never too many values, and only what was put in; what was used lately stays | `HoldsAtMost`, `GetsWhatWasPut`, `Stays` |
| Settings | the later source wins, and only where it says something | `Settings.LaterWins` |
| Log, terminal | a line of the log is one line, and texts from others bring no codes for the terminal | `Log.OneLine`, `Terminal.ShowsWhatWasSaid` |
| Sorting | sorted, the same elements, equal ones in their order | `SortedIsSorted`, `SortedIsPermutation`, `SortedIsStable` |
| Router | every request gets one answer; 404 only when no route has a pattern for the path | `ResolveFound`, `ResolveNotFound` |
| State of a pure service | what every handler keeps, any run of requests keeps | `RunPreserves` |
| Forms, cookies | what is written is read back | `PiecesOfJoined`, `ReadsBack` |
| Rate limit | a client gets `count` at once, and one more for each `time / count` | `NotTooMany` |
| CORS | a page whose origin is not allowed gets no permission | `OtherOriginsGetNothing` |
| Files of a page | no path leads to a file that is not part of the page | `Assets.Answer` |
| Windows of the desktop | a window stays on its own pages, and only a click opens the browser; one that fits the screen it was made for fits every other | `Decide`, `StrangersStayOut`, `Fitted` |
| Calls of a page | an input that breaks the schema asks for nothing; what holds for two tasks holds for one after the other | `CallAsks`, `AsksThen`, `AsksMap`, `AsksElse` |
| Pages in Dafny | after each event and answer the page shows the view of its state; a text never becomes HTML, and CSS never gets out of its rule | `Page.Valid`, `Difference`, `EscapeRight`, `WriteWhole` |
| REST | a service gets only actions that it accepts; a refusal is 400, 401, 403, 404, 405, 415 or 422 | `RestServer.Fits`, `RefusalStatuses` |
| Tools for models | only a POST from an allowed origin calls a tool, with the token of the request, and no argument is lost | `Receive`, `SameCaller`, `ArgumentsArrive` |
| Tokens (JWT) | what is accepted was signed by one of the keys, in the way of that key, and keeps all of the rules | `Jwt.Check` |
| Encryption, passwords | what was sealed is opened with the same key and purpose; the right password is accepted | `Sealed.Seal`, `Passwords.Hash` |
| Codes of an app | an accepted code is that of a later step than the last one | `Codes.Check` |
| Mail | whatever the texts are, the message has exactly its headers and its parts; no line ends it or is a command | `Mail.OnlyTheseHeaders`, `OnlyTheseParts`, `Mail.Lines`, `Smtp.Ask` |
| Jobs | a job leaves the table only when it was done; whoever lost it changes nothing any more | `Jobs.After`, `SettledByWhoHasIt` |
| SQL | the text is the same whatever the values are | `TextIgnoresValues`, `InQuotesIsOneText`, `LikeTextIsLiteral` |
| Documents of MongoDB | what is sent, as JSON, says which condition it is, so a text of a user is never an operator; no change is lost when several go together | `SameTextSameCondition`, `EveryChangeIsMade` |
| S3 | a signature is for one request, but for the order of its headers and of its query | `Aws.SignsOneRequest` |
| Plans | a plan of queries changes nothing, whatever the database replies; what holds for two plans holds for one after the other | `AllOnlyReads`, `AsksOnlyThen`, `AsksOnlyMap` |
| Long lists | the conditions that `Continued` uses cut a list into parts that are, one after the other, the list, every row once and in order; a place that a client sends can only add a condition to those of the query | `PagesAreTheList`, `StaysWithin` |
| Transactions | comments, spaces and semicolons in front of `COMMIT` do not hide it from the check | `LeadChangesNothing` |
| Checks of tests | `Has` finds nothing wrong only when every place is as asked; a value that `Explore` makes to be wrong does not follow the schema | `Like.Problems`, `TestShapes.Bad` |
| Tables | a row that is written is read back as the same value | `Table1IsCorrect` ... `Table10IsCorrect` |

The `.md` next to each module has the exact statements and their limits.

## Contracts taken on trust

There is no `assume` in the packages. These externs, methods and functions written in C#, promise more than their types say:

| Extern | What it promises |
|---|---|
| `Console.ReadLine`, `Files.Reader.ReadLine` | a line contains no line break |
| `Console.ReadBytes(maxCount)` | at most `maxCount` bytes |
| `Terminal.WindowWidth` | at least one column |
| `Env.Exit` | it never returns |
| `Clock.MonotonicNanoseconds` | the result is not negative |
| `Shared.Create`, `Shared.Cell.Read`, `Shared.Cell.Update`, `Shared.Cell.WaitUntil` | the value of a cell always keeps the promise it was made with; `WaitUntil` also says truly what `p` says of the value |
| `Shared.NewLock` | the object is new |
| `Parallel.Map` | `ys[i] == f(xs[i])` for each |
| `Parallel.Run`, `Parallel.Start` | one result for each task, in their order; what `Start` returns is there |
| `Hash.Sha256`, `Hash.HmacSha256` | 32 bytes, and the same for the same input |
| `Crypto.Pbkdf2` (`Derived`) | a key of the length that was asked for |
| `Crypto.GcmSeal` | 16 bytes more than the text, and `GcmOpen` with the same key, nonce and context gives the text |
| `Http.WebSocket.NewRooms` | the object is new |
| `Desktop.NewNative` | there is an object behind a window |
| `Ui.Pack`, `Ui.Unpack` | what was put in comes out, for types whose values can be told apart as JSON (`IsData`; `SchemaIsData` proves it from a schema) |
| `Ui.Noted` | it is true: it only tells the page what a view asks for |
| `Ui.Cached` | `Cached(view, input) == view(input)` |
| `UiChanges.IsSame`, `UiChanges.IsSameList` | what is the same object is equal |
| `UiPage.NewBrowser` | the object is new, and shows nothing yet |

All other externs are trusted to return a value of their type and not to throw. `plus-http-server` is also trusted for its concurrency:
see [handlers in parallel](decisions/parallel-handlers.md); so is `plus-sqlite`, whose writers wait in [a line and share transactions](decisions/databases.md).
`Scrypt.Derive` has an algorithm of its own in C# (RFC 7914, tried with the numbers of the RFC): Dafny checks the length of the key only.
`plus-redis` speaks the protocol of Redis itself: trusted is that each answer goes to the call that asked for it, and that a connection which failed is not used again (`RedisExterns.cs`, 500 lines).
`plus-zstd` trusts ZstdSharp; that no more than the limit comes back is checked in Dafny again. `Plus.Files` is trusted that `WriteNew` makes a file which was not there and that `Move` puts it in the place of another one as a whole: on these rests `Replace`.
`plus-mongo` trusts MongoDB.Driver, and its own way from JSON to BSON and back. `plus-desktop` has the largest externs, for three systems: trusted are its threads, that it knows which handlers still run when a window is closed, that the web view asks before it goes anywhere and sends the requests of its pages here, and that a call arrives as the page made it: its secret key is checked in C#. On Windows C# also decides whether a request says that it comes from a page of the program, or is the window itself going somewhere.

`plus-ui` is trusted for what a browser does with a change (`UiExterns.js`; the trait `Browser` says what it has to do), for its events, requests and timers, and for the [rewriting of the
JavaScript](../tools/README.md#page) that Dafny makes: `Script.dfy`, which is proved to stay within its bounds and to end, but not to keep the meaning, and `UiRuntime.js`, the numbers, maps and sets.
JavaScript [of your own](../packages/plus-ui/src/Ui.md#css-and-javascript-of-your-own) in a page is trusted too; only the shape of its answers is checked.

`dafny-plus build` proves what is yours, also packages in other folders. It names those that it takes as proved: the packages of dafny-plus, which `scripts/check.sh` proves for every change, and those of the
registry, which checks their proofs itself. It knows the ones of dafny-plus by the names of their folders. If you have changed them, or want to see it, `build --all` and `lem build` prove them too. With `--no-verify` nothing is proved, and `build` says so.

Beyond that you trust Dafny and its solver, its C# compiler, .NET, and the database; and that `dafny-plus build` leaves the meaning of a program alone when it
[makes it faster](../tools/README.md#what-build-does-for-speed):

- It moves fixed texts and constants of the C# code into fields, and marks short functions. It reads the code token by token, and texts inside of others and in comments stay as
  they are (tested). So a constant is calculated once, and an extern function in it is called once. When a constant halts,
  the program says so and ends as it would without this.
- It puts its own class for sequences in place of the one of Dafny's runtime, some 400 lines of C# ([Sequences.cs](../tools/dafny-plus/runtime/Sequences.cs)). `scripts/check.sh programs`
  does 23,000 random operations on sequences of ten types with both and compares what they print, also when eight threads read
  one at the same time. In one case only ours works: `circles[0 := square]`, where a sequence of a class is used as one of its trait. `dafny-plus build --plain` does without it, as `dafny build` and `lem test` do.

One thing in Dafny itself is wrong, and dafny-plus does not repair it: in .NET, two fractions that are equal but were calculated in different ways, `0.0 / 9.0` and `0.0 / 6.0`, count as two in a `set<real>` and as two keys of a map, against what is
proved. So do not use `real` there. In a page they are one.

## Tested, not proved

- The C# files: some 600 `{:test}` methods, on .NET and again in one native executable, and programs that talk to each other over HTTP and HTTPS.
- Windows: `tools/desktop-live` tries 50 things in real ones, on Linux, Windows and macOS, for each choice of GPU, and ends windows while a handler runs. The machines of CI for Linux and Windows have no GPU, and those for macOS a virtual one; the one with an Intel processor cannot draw WebGL, which is left out there.
- `Process`: next to programs that end late, never, or with children that go on. Not with one that this program may not end, such as one behind `sudo`.
- `Files.Below` and `Reachable` on Windows: `tools/files-live` makes links, closed folders, odd names and long paths on a machine of CI, and compares. The rest of `Files` is tested on Linux only.
- Pages: `tools/page-live` goes through 400 random ones in Chrome, and after each change compares what the browser has with what Dafny says. It also tries thousands of odd values of CSS, and prints 60 lines about numbers, texts, maps and more there and
  on .NET, and they are the same. Two things look different when a program prints them, both by design: a text of one character inside of a collection is written like the character, and fractions are reduced.
  `tools/page-events` clicks, types and goes back in Chrome as a user does, once by itself and once with Playwright. The scenarios of [plus-ui-test](../packages/plus-ui-test/README.md), of the page template and of Jars run in it as well as without it, so the two ways of trying a page are
  compared by the same tests. What stands in for a browser there is itself only tested. `driver.mjs` tries what a page can get at there: the files next to it, and no server.
- That texts in TOML, YAML and Markdown, and patterns, mean what they mean elsewhere: the official suites of the three formats, and thousands of random texts that other readers read as well. The numbers are with
  [Toml](../packages/plus-core/src/Toml.md), [Yaml](../packages/plus-formats/src/Yaml.md), [Markdown](../packages/plus-formats/src/Markdown.md) and [Regex](../packages/plus-regex/src/Regex.md).
- That HTML is read as browsers read it: the official suites of tags and of trees, and hundreds of thousands of random pages and selectors next to jsdom. How a browser cuts a text into tags is what the proof about [SafeHtml](../packages/plus-formats/src/SafeHtml.md) is based on,
  so its results were also put into pages in Chrome. That the elements and attributes that it allows are harmless is a judgment and no proof.
- That the tables of [Unicode](../packages/plus-unicode/src/Unicode.md) are right: each result for every character and for 200,000 random texts next to Go and its `x/text`, and the official test of the normal forms.
- That dictionaries mean what they mean elsewhere: four large ones, made from Wiktionary by another program. Archives of up to 142 MB in `.tar.zst` were unpacked to the same files as by `tar`.
- That archives, patterns for paths and time zones mean what they mean elsewhere: next to `tar`, `zip` and `zoneinfo` of Python, and bash.
- What users do with all of it: eight areas were [tested from the outside](../PLAN.md#phase-8--tested-from-the-outside-before-the-first-release-added-on-the-owners-request-2026-12-28) before the first release, and nine
  [with all packages](../PLAN.md#phase-20--a-hunt-for-bugs-in-all-packages-added-on-the-owners-request-2026-12-31) after the second.
- That no proof passes only by luck: `scripts/flaky.sh` proves everything several times, each time with other random numbers for the solver.
- The example service: `Explore` of [plus-test](../packages/plus-test/src/Explore.md) asks it hundreds of things that its endpoints allow or refuse, in each run of the tests.
- That databases read quotes as the lemmas say, and add up correctly: the same tests run on SQLite, PostgreSQL and MySQL.
- That a list part by part is the same as the whole one: with 68 orders on all three databases. The proof takes for granted that a database orders and compares values in the same way.
- That no statement ends a transaction behind the back of the library: SQLite is asked about each one, PostgreSQL takes one statement at a time and tells its state, and MySQL
  has a savepoint that is gone with the transaction. A procedure of MySQL can still do it, and is found out at the end, unless a deadlock comes in between.
- That a plan is performed as one transaction, and leaves nothing behind when it stops: on all three databases. In SQLite also when many share a
  transaction, and some of them stop, fail, or break its `COMMIT`. `Plus.Web` as well has tests, and no lemmas of its own.
- That the algorithms of `plus-crypto` are the usual ones: examples of the standards, and tokens exchanged with PyJWT. That nobody can guess a password or make a signature is
  what everybody assumes about these algorithms, and no theorem here.
- Mail: with a real server and the reader of Python, also with hostile texts.
- That no job is lost: three programs did 3000 jobs on each database, and were killed 28 times in the middle; and a server that was away for some seconds. That the SQL of `Jobs` takes and settles as the lemma says is only tested.
  So is what happens when the database refuses one of them: the others go on.
- That `Compress.Inflate` takes a piece without an end, as dictzip files have them: .NET says "truncated" then, in words that this package looks for. A .NET that says it otherwise makes `.dict.dz` files unreadable, and the tests fail.
- That half of a compressed answer is never taken for the whole: for gzip, deflate and Brotli, with and without a length. It rests on a switch of .NET 8, `System.IO.Compression.UseStrictValidation`, which the client sets for the whole program. A later .NET without it
  would fail these tests.
- Redis, MongoDB and S3: the tests talk to real servers, Valkey, MongoDB and the S3 gateway of Versity. By hand also MinIO, Redis 7.0, passwords and TLS with right and wrong certificates, and servers that stop and come back. The signatures for S3 are
  those of the examples of Amazon. Amazon's own S3 was not tried.
- That large input is no trouble: long texts, deep JSON, a million digits. How time grows with the input is [measured](benchmarks.md), since Dafny says nothing
  about time.

## Not claimed

- That a program always answers, or answers in time. Methods that wait for the world are marked `decreases *`.
- That a `RestServer` service gives the answers that `Answers(...)` lists: that is documentation. (`Returns(...)` of `Plus.Web` is both.)
- Anything about platforms other than Linux x64, but for the windows of `plus-desktop`.
- An audit by people. Reviews so far were done by language models; [PLAN.md](../PLAN.md#25-building-the-first-packages-cloud-session-2026-12-26) lists what they found.
