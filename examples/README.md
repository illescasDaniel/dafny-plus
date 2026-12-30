# Examples

Real programs, each one native executable. CI proves, builds and runs all of them.

| | What it shows | With |
|---|---|---|
| [**split-bill**](split-bill/src) | a rule about money, proved, as a web service with a database and its client: the one in the [main README](../README.md) | plus-web, plus-sqlite |
| [**tasks-server**](tasks-server/README.md) with [tasks-client](tasks-client/src/Main.dfy) and [tasks-model](tasks-model/src/Model.dfy) | the large one: accounts, three databases, files, live events, a page and tools for models | nearly everything |
| [**stargazer**](stargazer/README.md) | a desktop program: a sky in WebGL, a database, a menu, dialogs, two windows | plus-desktop, plus-web, plus-sqlite |
| [**jars**](jars/README.md) | a desktop program that is Dafny only, also its page: money in six jars, and the sums are proved | plus-desktop, plus-ui |
| [smoke](smoke/src/Smoke.dfy) | tries a service that runs somewhere, with scenarios: given, when, then | plus-test |
| [http-notes](http-notes/src/HttpNotes.dfy) | an API as a pure state machine, over HTTP and HTTPS; its state stays valid whatever is asked | plus-http-server |
| [http-get](http-get/src/HttpGet.dfy) | a small `curl` | plus-http |
| [wc](wc/src/Wc.dfy) | counts lines, words and bytes of files of any size; proved: the pieces add up to the whole | plus-sys |
| [jsonl-filter](jsonl-filter/src/JsonlFilter.dfy) | filters JSON lines; proved: a line that is kept does match | plus-core |
| [csv2json](csv2json/src/Csv2Json.dfy) | turns a table into JSON, in memory; proved: every field arrives | plus-core |
| [sha256](sha256/src/Sha256.dfy) | prints what `sha256sum` prints | plus-sys |

## Run one

After `scripts/setup.sh`, as in the main README:

```bash
scripts/dafny-plus.sh build examples/wc
```

```bash
examples/wc/bin/wc README.md
```

The input and expected output that CI compares are in [samples](samples).
