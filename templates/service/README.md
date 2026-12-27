# plus-service

Notes as a web service. A start for services with [dafny-plus](../../README.md).

| File | |
|---|---|
| `src/Model.dfy` | the data, and how it looks as JSON |
| `src/Store.dfy` | the tables, their migrations and queries |
| `src/Notes.dfy` | the endpoints, what each one does, and the proof that the service gets only what it accepts |
| `src/Main.dfy` | reads the settings and serves |
| `tests/NotesTests.dfy` | asks the service without a network, on a database in memory |

To make it yours: rename the module `Notes` and its file, `NotesModel`, `NotesStore` and `NotesTests`, the `NOTES_...` variables in
`Main.dfy`, and the tool names; the compiler finds what is left.

```bash
../../scripts/quick.sh verify && ../../scripts/quick.sh test           # while you change it: about a minute
```

```bash
lem lock && lem build                                                  # prove it, with all packages: about 8 minutes
```

```bash
DirectoryBuildPropsPath=$PWD/Directory.Build.props lem test            # run the {:test} methods
```

```bash
../../scripts/dafny-native.sh .                                        # one native executable: bin/plus-service
```

```bash
bin/plus-service                                                       # then open http://127.0.0.1:8080/docs
```

Language models can use it: `claude mcp add --transport http notes http://127.0.0.1:8080/mcp`.

There are no users yet: whoever can reach the port can read and change everything. It listens on this machine only, and refuses pages
of other sites; behind a proxy, set `NOTES_HOST` to the name that it is asked for.
[`examples/tasks-server`](../../examples/tasks-server/src/Main.dfy) shows accounts, tokens, sessions, files, streams and
other databases.
