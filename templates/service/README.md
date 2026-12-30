# plus-service

Notes as a web service. A start for services with [dafny-plus](../../README.md).

| File | |
|---|---|
| `src/Model.dfy` | the data, with notes that say how it looks as JSON and in the database |
| `src/Model.derived.dfy` | made from these notes: run `../../scripts/dafny-plus.sh derive src` after a change |
| `src/Store.dfy` | the migrations of the tables, and the functions that say what to do |
| `src/Api.dfy` | the endpoints: what each one reads, and which function gets it |
| `src/Main.dfy` | reads the settings and serves |
| `tests/NotesTests.dfy` | [scenarios](../../packages/plus-test/src/Test.md): given, when, then. They ask the service without a network, on a database in memory |
| `tests/NotesTests.derived.dfy` | the test methods for them, which `test` writes |

To make it yours: rename the modules `NotesModel`, `NotesStore`, `NotesApi` and `NotesTests`, and the tool names; the compiler finds what
is left. The settings are the environment variables `DATABASE`, `PORT` and `HOST_NAMES`.

```bash
../../scripts/dafny-plus.sh verify && ../../scripts/dafny-plus.sh test # while you change it: about a minute
```

```bash
lem lock && lem build                                                  # prove it, with all packages: about 8 minutes
```

```bash
DirectoryBuildPropsPath=$PWD/Directory.Build.props lem test            # the {:test} methods, as `derive` or `test` wrote them the last time
```

```bash
../../scripts/dafny-plus.sh build                                      # one native executable: bin/plus-service
```

```bash
bin/plus-service                                                       # then open http://127.0.0.1:8080/docs
```

Language models can use it: `claude mcp add --transport http notes http://127.0.0.1:8080/mcp`.

There are no users yet: whoever can reach the port can read and change everything. It listens on this machine only, and refuses pages
of other sites; behind a proxy, set `HOST_NAMES` to the name that it is asked for.
[`examples/tasks-server`](../../examples/tasks-server/README.md) shows accounts, tokens, sessions, files, streams and
other databases.
