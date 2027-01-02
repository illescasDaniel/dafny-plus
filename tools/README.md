# dafny-plus

The commands for a project that uses the packages. One .NET tool, for every system with .NET 8 or later; only tried on Linux x64.

| | |
|---|---|
| `dafny-plus derive src` | writes the JSON schemas and tables of [annotated datatypes](#derive), and the calls of [annotated functions](#functions-for-a-page). For `derive tests`, the methods that try [scenarios](#scenarios) |
| `dafny-plus verify` | proves your files, or `verify src/X.dfy` one of them, with only what it needs of the others, so that unfinished files are not in the way. Not the packages again: 20 to 60 s instead of minutes. `--users` also proves [the files that need them](#the-files-that-need-a-file), and `--seeds 5` finds [proofs that pass by luck](#proofs-that-pass-by-luck) |
| `dafny-plus test` | runs the `{:test}` methods, without proofs. Those for [scenarios](#scenarios) are written first. `--browser chromium`, `firefox` or `webkit` tries [pages](../packages/plus-ui-test/README.md) in one, with Playwright |
| `dafny-plus build` | proves your files, and packages in folders of your own, and makes one native executable in `bin/`, in about a minute. `--all` proves all packages; `-o FOLDER` for another place; [`--plain`](#what-build-does-for-speed) leaves the C# as Dafny wrote it; `--source FOLDER` writes the C# project there and does not compile it |
| `dafny-plus dev` | shows a [page in Dafny](#page), or a desktop program with [its page](#embed-a-page-in-the-program), as you write it, without proofs |
| `dafny-plus package` | builds, and makes [an installer](#package) in `bin/` |

Options for Dafny come last: `dafny-plus verify -- --cores:4`, or `dafny-plus build -- --no-verify` right after `verify`.

**Which proofs run.** `verify` proves `src/`, or the files that you name, and takes everything else as proved. `build` also proves the packages in folders that
`lemmata.toml` names, except for those that are called like one of dafny-plus. It says which ones it takes as proved: those of dafny-plus and of the registry. That was done before their release, and here it takes 15 minutes or more, and
several GB of memory. To do it on your machine, run `lem build` once, or `dafny-plus build --all`. When you publish a package of your own, `lem build` and `lem test` use the others exactly as its users will.

### The files that need a file

A change in `X.dfy` can break a proof in another file, also in one that never names `X`: Dafny looks into the body of a function from wherever it is called. `verify src/X.dfy` does not prove those, and says so:

```
not proved again: 3 files that need it (Main.dfy, Notes.dfy, NotesTests.dfy); `verify --users` proves them too
```

`dafny-plus verify --users src/X.dfy` proves `X.dfy`, all files of `src/` and `tests/` that need it, and those that need these.

### Proofs that pass by luck

The solver starts from random numbers, and a proof that is hard for it can pass with some of them and fail with others: after a change somewhere else, or for whoever uses your package. `dafny-plus verify --seeds 5`, or
`--seeds 5 src/X.dfy`, proves everything five times, each time with others, and says what it found:

```
failed: Notes.Sorted (correctness): 2 of 5 times, 0.9 to 30.0 s
slow: Notes.Merge (correctness): 0 of 5 times, 8.1 to 12.4 s
41 proofs, 1 failed at least once, 1 are slow
```

The limit is 30 s for a proof, as `lem build` has it, unless `lemmata.toml` or `-- --verification-time-limit:60` says another one; slow is what needed more than a third of it. Exit code 1: a proof failed at least once. 2: it could not prove, for
instance because a type is wrong. To see why a proof fails each time, use `verify` alone. It takes as long as five times `verify`, so it is for new proofs, and before a release.

### Several commands at once

Each `verify` and `build` uses two cores for its proofs and can need several GB, so several at the same time, as coding agents run them, can take all the memory; proofs then fail that are right. With `DAFNY_PLUS_PROOFS=2` in the environment no more than two
commands of this user prove at the same time, in whatever project, and the others wait and say so. Without it there is no limit. All commands need the variable: one without it does not count. One that is stopped gives its place back.

### What it adds to what Dafny says

**Names that are not there.** When Dafny does not find a function, a member, a type, a named argument or a module, the nearest names follow, at most three, and the page with all of them when there is one next to the file:

```
src/Main.dfy(6,39): Error: unresolved identifier: ToLower
Text has no ToLower. Nearest: Text.ToLowerAscii, Text.ToLowerAsciiChar. All names: /home/me/packages/plus-core/src/Text.md
```

Near is: other capital letters, one or two letters more, less or other ones in a long name, or the words of one in the other. Nothing is said about variables, nor about Dafny's own library, nor when several types have the name of the one that Dafny speaks of.

**Long lists in functions.** `note: Words.dfy:120: these 40 values are made again at each call of IsStop; a const is made once`. That is for lists, sets and maps of 16 or more values that are always the same, in a `function` or `predicate`:

```dafny
predicate IsStop(word: string) { word in ["a", "an", "and", ...] }

const Stops := ["a", "an", "and", ...]
predicate IsStop(word: string) { word in Stops }
```

It is a note of `verify` and `build`, and changes no exit code. Not for a project that is only a page: its script makes such a list once in any case.

In a checkout of this repository it is `scripts/dafny-plus.sh COMMAND`. It is not on NuGet yet; download `dafny-plus.VERSION.nupkg` of a
[release](https://github.com/illescasDaniel/dafny-plus/releases) and name its folder:

```bash
dotnet new tool-manifest && dotnet tool install dafny-plus --add-source ~/Downloads
```

```bash
dotnet dafny-plus verify
```

`verify`, `test` and `build` read `lemmata.toml` as `lem` does: its options, and packages with a path or from the registry. They always take the files in `src/`,
also through links, whatever `to_export` says. To run only some tests: `dafny-plus test -- --methods-to-test Notes` takes those with `Notes` in their full name.
Several builds of a project can run at the same time: each has a folder of its own in `.dafny-native`, and the program appears in `bin/` when it is complete. A build that fails leaves its
folder there, says where, and the next one removes it.

`build` also takes files, `dafny-plus build hello.dfy Externs.cs`. It needs clang or gcc. NuGet packages and static libraries are named in comments of the C# files,
`// nuget: Npgsql 8.0.6` and `// static: e_sqlite3 = libsqlite3.a -lm`.

.NET compiles native programs only for the system that it runs on. For Windows and macOS let Linux translate, `dafny-plus build --source made`, and there run
`dotnet publish made/NAME.csproj -c Release -o bin` with .NET 8 and a C compiler (Visual Studio Build Tools, Xcode). [desktop.yml](../.github/workflows/desktop.yml) does this.
Static libraries, such as SQLite, are not in that project, as each system has its own: `build` names them, and you add them there.

## page

A page whose code is Dafny, with [plus-ui](../packages/plus-ui/README.md). `lemmata.toml` names the function that it shows:

<!-- from templates/page/lemmata.toml -->
```toml
[page]
view = "TodoPage.App"             # the function that the page shows
title = "To do"
```

`build` makes `bin/index.html`: one file, with the script in it. It needs no Node.js, and opens without a server. `dev` shows the page at an address on this machine and shows it again after each change of
a Dafny file, in some 5 s. What Dafny has to say about a mistake is then on the page.

| More keys | |
|---|---|
| `language = "pt-BR"` | the language of the page; `en` without it |
| `files = "public"` | a folder that goes along: pictures, fonts, a style sheet. When it has an `index.html`, that one is used, and the script is `app.js` next to it. It needs `<div id="app">` and `<script src="app.js" defer>` |

`preferredTarget = "js"` in `[package]` says that there is nothing but the page. `templates/page` begins with this: `scripts/new-project.sh page ~/list`.

**In a desktop program.** With `[page]` and a `Main` in the same project, `build` puts the page into the program, where `Start(options, calls, page := "page")` finds it, and `dev` opens the window with it.
`derive` then writes a second file for a `Calls.dfy` with `{:call}`: `Calls.page.derived.dfy`, with the same functions for the page. `import Program = CallsPage`, and `Program.Add("milk")` is a task of the page.
What both need, such as datatypes, belongs in a module without calls. [jars](../examples/jars/README.md) is made like this.

**What makes the script small and fast.** Dafny can write JavaScript, with a runtime of its own in which every number is an object and every text a list. `build` rewrites it: numbers become
those of the browser, with a `BigInt` only where one is too large, texts its strings, what the page does not use is left out, and names get short. `--plain` keeps the long names, to find something in it. You trust this as you trust Dafny's own compiler;
`scripts/page-live.sh` compares what programs print in Chrome and on .NET. JavaScript [of your own](../packages/plus-ui/src/Ui.md#css-and-javascript-of-your-own)
stays as it is, but for externs of a package, in `XExterns.js`: those are made small as well, and need all their semicolons for that.

## embed: a page in the program

A folder of files can be part of the program, for the pages of [plus-desktop](../packages/plus-desktop/README.md) or of a server. One folder, inside of the project, read with
[`Assets.Load("web")`](../packages/plus-http/src/Assets.md):

```toml
[embed]
folder = "web"
```

That is all for HTML, CSS and JavaScript written by hand. **React, Svelte, TypeScript** and all else that has a `package.json` need three lines more:

<!-- from templates/desktop/lemmata.toml -->
```toml
[embed]
folder = "web/dist"               # the page, inside of the program
from = "web"                      # it is built from here, with `npm run build`
types = "web/src/dafny.ts"        # what the page can call, written from the functions with {:call}
dev = "http://localhost:5173"     # `npm run dev`, for `dafny-plus dev`
```

`Start` then says `page := "web/dist"`. `build` and `package` install the packages of the page when they are missing, and run its `build` script. `dev` writes the types; when they have changed since, `build` writes them, says so and has to run again. The lock file decides between npm, pnpm, yarn and bun. `dev` runs its
server and the program next to each other: a change of the page shows at once.

Two templates begin with this, for [TypeScript](../templates/desktop) and for [React](../templates/desktop-react): `scripts/new-project.sh desktop-react ~/notes`.

## package

An installer, from a table in `lemmata.toml`:

<!-- from templates/desktop/lemmata.toml -->
```toml
[app]                             # for `dafny-plus package`
title = "Notes"
id = "org.example.notes"
maker = "You"
icon = "app.png"
```

`id` stays the same for all versions: by it a system knows that one takes the place of another. The version is that of `[package]`. `icon` is a square PNG. `categories`, `depends` and `recommends` are for Linux:
[where it is in the menu](https://specifications.freedesktop.org/menu-spec/latest/category-registry.html), more packages that it needs, and those that it is better with.

| On | |
|---|---|
| Linux | a `.deb`, written without the tools of Debian; the web view comes with it when the program has windows |
| macOS | a `.dmg` with the `.app` |
| Windows | an `.msi`, for one user and without an administrator. There is no `package` there: `dafny-plus build --source made` on Linux, and on Windows `dotnet publish` as above, then `powershell -ExecutionPolicy Bypass -File made/package.ps1` |

They are not signed: macOS and Windows warn before they open a program that was downloaded. Signing needs an account with Apple, or a certificate.

## What build does for speed

The C# that Dafny writes says what the program does, and is slow in a few places that have nothing to do with your code. `build` repairs those, and programs
become about 1.6 times as fast:

- sequences: reading an element without a call, comparing and joining many characters at a time, slices without a copy ([Sequences.cs](dafny-plus/runtime/Sequences.cs));
- maps and sets with texts as keys: Dafny's hash only sees the end of a text, so 10,000 e-mail addresses in a map took 3 s, and now 17 ms;
- fixed texts and constants are made once, and not at each use (so an extern function in a constant is called once, and one that halts does so at the first use);
- `a[..n]` of an array copies once, and not twice; short functions are put at the place of their call.

It changes nothing about what a program does, and you trust it for that ([what it rests on](../docs/proofs-and-trust.md#contracts-taken-on-trust)). If you suspect it, build with `--plain` and compare.

A program with `Plus.Http.Server` uses up to 64 MB for new objects before the garbage collector looks at them, which is half of what makes long lists fast. For less memory
set another size, in hexadecimal: `DOTNET_GCgen0size=1000000` is 16 MB.

When there is no memory left, a program stops with one line, `[Program halted] out of memory: this program may use 512 MiB`, and exit code 137. (Not with `--plain`; a server
answers that request with 500 and goes on.) To give a program less than the machine has, use `DOTNET_GCHeapHardLimit=20000000`, in hexadecimal too, and not `ulimit -v`: .NET reserves more
addresses than it uses.

## derive

Writes the JSON schemas and the database tables of datatypes, from notes in the datatypes, and what a page needs to call a function. Why: [decision](../docs/decisions/derived-code.md).

<!-- from templates/service/src/Model.dfy -->
```dafny
datatype
  {:json}
  {:table "notes"}
Note = Note(
  {:generated}
  id: nat,

  text: string,

  {:time}
  created: int)
```

```bash
scripts/dafny-plus.sh derive templates/service/src            # writes Model.derived.dfy next to Model.dfy
```

```bash
scripts/dafny-plus.sh derive --check templates/service/src    # writes nothing; exit code 1 when a file is not up to date
```

`Model.derived.dfy` has the module `NotesModelDerived`: `NoteSchema()`, the table `Notes`, its columns `NoteId`, `NoteText` and
`NoteCreated`, and the lemmas `NoteSchemaIsCorrect` and `NotesIsCorrect`. Commit it: it is code like any other, and shows in a review what a
note did. **It does not have to be trusted**: Dafny proves what it wrote, so a field that ends up in the wrong place does not pass.
What you add with `{:schema}` and `{:stored}`, and schemas of another module, it does not know: the lemma then has a `requires` that says what about them has to be true.

Each note on a line of its own, above what it is about, is easiest to read, and all examples here do it. For Dafny and for `derive`, a new line
is a space like any other. The notes of a datatype come after the word `datatype`: Dafny does not allow them in front of it.

What Dafny cannot see: a derived file that is older than its notes (`--check`, and `dafny-plus verify` and `build`, can), and a limit or a name that is not what you meant.

### Notes

| On | Note | |
|---|---|---|
| a datatype | `{:json}` | a schema. Several constructors without fields are names, such as `"low"` |
| | `{:table "tasks"}` | a table, and a constant for each column: `TaskId` for `id` of `Task` or `TaskRow` |
| | `{:tag "kind"}` | for constructors with fields: the field that says which one it is, when it is not `type` |
| | `{:changes "TaskChange"}` | on a row: `TaskChanges(change)`, the changes of columns that a `TaskChange` asks for |
| a constructor | `{:name "very-high"}` | its name in JSON and in the database |
| | `{:about "..."}` | its description, when it or another one has fields |
| a field, in JSON | `{:between 1, 200}` | limits of a number, or of the length of a text; also inside `Option` and `seq` |
| | `{:most 10}` | the length of a `seq`; of the outer one, when there are lists in it |
| | `{:time}`, `{:decimals 2}` | an `int` that is a time in ISO 8601, or a decimal number |
| | `{:default Normal}` | when it is left out. `Option` can always be left out |
| | `{:about "..."}`, `{:name "..."}` | its description; its name, when it is not the one of the field |
| | `{:schema Mine()}` | any other schema |
| a field, in a table | `{:generated}`, `{:key}`, `{:unique}` | |
| | `{:references TaskId, Cascade}` | or `Refuse`, which is the default, or `SetNull` |
| | `{:initially 0}`, `{:column "..."}` | for a column added later; its name, when it is not the one of the field, in snake case |
| | `{:stored T.JsonOf(PlaceSchema())}` | any other type of a column; `T` is `Plus.Tables` |

**Several constructors, some with fields,** become an object that says which one it is: `datatype {:json} Event = Ready | Added(id: nat)` is
`{"type":"ready"}` or `{"type":"added","id":7}`.

**`{:changes}`** is for `PATCH`. Each field of the change goes to the column with its name: `Option` when it is there, `Edit` when it is there or null, any other
always. A field without such a column is an error, so none is forgotten; one that is not for a column is named after the datatype:
`{:changes "TaskChange", "project"}`. The change can be in another file of the project, or in one of its packages.
When there are several with that name, the one of the same module counts, then one of a module that yours opens; otherwise say which, `{:changes "Places.TaskChange"}`.

**One schema is enough** for a [CSV file](../packages/plus-core/src/Rows.md), a [command line](../packages/plus-core/src/Commands.md) and the
[query of a request](../packages/plus-rest/src/Rest.md): they take what `{:json}` makes, and need no notes of their own.

### Functions for a page

`{:call}` on a function makes it one that the page of a [desktop program](../packages/plus-desktop/src/Desktop.md) can call:

<!-- from templates/desktop/src/Calls.dfy -->
```dafny
  function {:call} Add(text: string): Task<seq<Note>> {
    if text == "" then Stop("Write something first.") else Notes.Change((notes: seq<Note>) => Added(notes, text))
  }
```

The module `ListCallsDerived` then has `Calls()`, a list for `Start`, and the page has `dafny.add("milk")`. What the function takes and answers can be numbers, texts, `Option`, `seq` and datatypes
with `{:json}`. More than one parameter become an object, with the notes of fields where they are needed. The name in the page is the one of the function with a small letter, or that of `{:name "..."}`.

### Scenarios

`{:scenario}` on a function that returns a [`Scenario`](../packages/plus-test/src/Test.md) makes it a test; so does one for [pages](../packages/plus-ui-test/src/PageTest.md). `NotesTests.derived.dfy` has a module `NotesTestsScenarios` with a method for each:

<!-- from templates/service/tests/NotesTests.derived.dfy -->
```dafny
method {:test} ChecksTheText()
  decreases *
{
  var all: seq<(string, nat)> := [("", 422), ("milk", 201)];
  var texts := ["(\"\", 422)", "(\"milk\", 201)"];
  expect |all| > 0, "there are no cases";
  var failed := 0;
  Report.Begin();
  for i := 0 to |all| {
    var (text, status) := all[i];
    var site := NotesTests.Open();
    var ok := Testing.Holds(site, NotesTests.ChecksTheText(text, status), if i < |texts| then texts[i] else "");
    if !ok { failed := failed + 1; }
  }
  expect failed == 0, Report.Summary(failed, |all|);
}
```

| | |
|---|---|
| `{:scenario}` | a test. In front of the name of a function |
| `{:cases [("", 422), ("milk", 201)]}` | the values of its parameters, one run for each: a list, or whatever is one, such as the name of a constant. Needed when there are parameters |
| `{:site}` | on `method Open() returns (site: Site)`: where they are tried. One in the same module, or one in the folder of the tests or in one around it, up to the project |

### Tables and JSON

The two are apart: the limits of JSON are not in the database. A datatype can have both while the API shows everything that is stored; for a
column that is nobody's business, make two datatypes, as in the [task list](../examples/tasks-server/src/Rows.dfy). Every note is in
[Sample.dfy](derive-sample/src/Sample.dfy), and what became of it in [Sample.derived.dfy](derive-sample/src/Sample.derived.dfy).

A note that would do nothing is an error: one that is not known, `{:between}` in a row that has no `{:json}`, `{:time}` together with `{:between}`,
`{:unique false}`.

### Good to know

- **Names:** a field `schema` of `Note` would be a second `NoteSchema`, and a datatype `Option` would hide the one of Dafny. Derive refuses these, and says why, as well as two fields with one name in JSON.
- **What is in a note is copied** into the derived module. `S` is `Plus.Schema` there, `T` is `Plus.Tables`, and your module is open. With a comma between `<` and `>`,
  put it into a function of yours: `{:default NoPair()}` and not `{:default Pair<int, int>(0, 0)}`.
- **Types of another module:** open that module and the derived one, `import opened Places` and `import opened PlacesDerived`. For a column with names from there,
  say `{:stored T.Choice(LevelNames)}`.
- **`{:stored}` is the whole type:** for an `Option` write `{:stored T.Nullable(...)}`. Type synonyms need it as well, `{:stored T.Nats()}` for `type ItemId = nat`.
- **Names of columns** are in snake case: `userID` is `user_id`. Changing the name of a field changes the column, which needs a migration, or `{:column "old_name"}`.
- **A module `A.B`** gets `A_BDerived`, outside of `A`.

Write by hand, with the same functions: datatypes with type parameters, with more than ten fields in one constructor alone, that contain
themselves (a tree), or whose JSON has another structure. A field of type `Place` uses `PlaceSchema()`, whoever wrote it.
