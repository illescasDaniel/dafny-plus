# dafny-plus

The commands for a project that uses the packages. One .NET tool, for every system with .NET 8 or later; only tried on Linux x64.

| | |
|---|---|
| `dafny-plus derive src` | writes the JSON schemas and tables of [annotated datatypes](#derive) |
| `dafny-plus verify` | proves your files, or `verify src/X.dfy` one of them, but not the packages again: 20 to 60 s instead of minutes |
| `dafny-plus test` | runs the `{:test}` methods, without proofs |
| `dafny-plus build` | proves everything and makes one native executable in `bin/`. `-o FOLDER` for another place; [`--plain`](#what-build-does-for-speed) leaves the C# as Dafny wrote it; `--source FOLDER` writes the C# project there and does not compile it |

Options for Dafny come last: `dafny-plus verify -- --cores:4`, or `dafny-plus build -- --no-verify` right after `lem build` has proved everything. Before you are
done, run `lem build` and `lem test` all the same: they use the packages exactly as others will.

In a checkout of this repository it is `scripts/dafny-plus.sh COMMAND`. It is not on NuGet yet; download `dafny-plus.VERSION.nupkg` of a
[release](https://github.com/illescasDaniel/dafny-plus/releases) and name its folder:

```bash
dotnet new tool-manifest && dotnet tool install dafny-plus --add-source ~/Downloads
```

```bash
dotnet dafny-plus verify
```

`verify`, `test` and `build` read `lemmata.toml` as `lem` does: its options, and packages with a path or from the registry.
Several builds of a project can run at the same time: each has a folder of its own in `.dafny-native`, and the program appears in `bin/` when it is complete. A build that fails leaves its
folder there, says where, and the next one removes it.

`build` also takes files, `dafny-plus build hello.dfy Externs.cs`. It needs clang or gcc. NuGet packages and static libraries are named in comments of the C# files,
`// nuget: Npgsql 8.0.6` and `// static: e_sqlite3 = libsqlite3.a -lm`.

A folder of files can be part of the program, for the pages of [plus-desktop](../packages/plus-desktop/README.md) or a server. One folder, inside of the project, read with
[`Assets.Load("web")`](../packages/plus-http/src/Assets.md):

```toml
[embed]
folder = "web"
```

.NET compiles native programs only for the system that it runs on. For Windows and macOS let Linux translate, `dafny-plus build --source made`, and there run
`dotnet publish made/NAME.csproj -c Release -o bin` with .NET 8 and a C compiler (Visual Studio Build Tools, Xcode). [desktop.yml](../.github/workflows/desktop.yml) does this.
Static libraries, such as SQLite, are not in that project, as each system has its own: `build` names them, and you add them there.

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

Writes the JSON schemas and the database tables of datatypes, from notes in the datatypes. Why: [decision](../docs/decisions/derived-code.md).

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

What Dafny cannot see: a derived file that is older than its notes (`--check` and `dafny-plus verify` can), and a limit or a name that is not what you meant.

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

The two are apart: the limits of JSON are not in the database. A datatype can have both while the API shows everything that is stored; for a
column that is nobody's business, make two datatypes, as in the [task list](../examples/tasks-server/src/Rows.dfy). Every note is in
[Sample.dfy](derive-sample/src/Sample.dfy), and what became of it in [Sample.derived.dfy](derive-sample/src/Sample.derived.dfy).

A note that would do nothing is an error: one that is not known, `{:between}` in a row that has no `{:json}`, `{:time}` together with `{:between}`,
`{:unique false}`.

### Good to know

- **Names:** a field `schema` of `Note` would be a second `NoteSchema`, and a datatype `Option` would hide the one of Dafny. Derive refuses these, and says why.
- **What is in a note is copied** into the derived module. `S` is `Plus.Schema` there, `T` is `Plus.Tables`, and your module is open. With a comma between `<` and `>`,
  put it into a function of yours: `{:default NoPair()}` and not `{:default Pair<int, int>(0, 0)}`.
- **Types of another module:** open that module and the derived one, `import opened Places` and `import opened PlacesDerived`. For a column with names from there,
  say `{:stored T.Choice(LevelNames)}`.
- **`{:stored}` is the whole type:** for an `Option` write `{:stored T.Nullable(...)}`. Type synonyms need it as well, `{:stored T.Nats()}` for `type ItemId = nat`.
- **Names of columns** are in snake case: `userID` is `user_id`. Changing the name of a field changes the column, which needs a migration, or `{:column "old_name"}`.
- **A module `A.B`** gets `A_BDerived`, outside of `A`.

Write by hand, with the same functions: datatypes with type parameters, with more than ten fields in one constructor alone, that contain
themselves (a tree), or whose JSON has another structure. A field of type `Place` uses `PlaceSchema()`, whoever wrote it.
