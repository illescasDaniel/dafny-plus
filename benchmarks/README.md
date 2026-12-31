# Benchmarks

Two questions: is any function of the packages slow, or slower the more it gets? And how do whole programs compare with the
same programs in other languages? The results are in [docs/benchmarks.md](../docs/benchmarks.md).

## Against other languages

`compare.py` runs four jobs in Dafny with these packages, C#, Go, Node and Python. Each program does all four, written the way
people write that language, with the usual library for the job:

| Job | What it does |
|---|---|
| `words FILE` | Lines, words and bytes of a text file, which has to be UTF-8 |
| `filter KEY VALUE` | The lines of JSON from standard input in which the key has the value |
| `csv2json` | A CSV file with a header from standard input, as a JSON array of objects |
| `serve PORT FILE` | A REST service for notes in SQLite: the newest ones, one, and add one, with inputs checked, errors as JSON, and one transaction for each new note |

| | Libraries | Runs as |
|---|---|---|
| Dafny | `examples/{wc,jsonl-filter,csv2json}` and `templates/service`, as they are | native executable |
| C# | minimal API, System.Text.Json with generated code | native executable (Native AOT) |
| Go | standard library, go-sqlite3 | native executable |
| Node | Fastify, better-sqlite3, csv-parse | one process for each core |
| Python | FastAPI, uvicorn, the `csv`, `json` and `sqlite3` of Python | one process for each core |

```bash
scripts/check.sh programs sessions          # builds the examples and the template
benchmarks/compare.py --build               # builds the others, and measures: about 100 seconds
benchmarks/compare.py --only dafny-plus,Go programs
```

It needs Go, .NET, Node, Python and [wrk](https://github.com/wg/wrk). The three programs that read a file must agree on their answers, and the services may not refuse a request; otherwise it says so.

The comparison is not quite even, in both directions. The Dafny service also writes a line to its log for every request, checks the
name of the host, looks for a limit on requests, and serves its documentation and tools for language models. The others do not, but no one proved
anything about them either. The SQLite is not the same either: the Dafny service is built with the one of the system, the others bring theirs. All programs share the machine with the one that sends the requests.

## Regular expressions and formats

`formats/` finds ten patterns in 4 MB of text, and reads or writes TOML, YAML, XML and Markdown, next to the usual libraries of Node, Python, .NET and Go. Everyone must find the same number of matches.

```bash
benchmarks/formats/compare.py --build       # builds all of them, and measures: some minutes the first time
benchmarks/formats/compare.py               # measures: about a minute
benchmarks/formats/compare.py regex         # one half: regex or formats
```

## Mail, tokens and jobs

`services/` makes and checks tokens, sends mail to a server that keeps nothing, and does jobs that do nothing, next to jsonwebtoken, nodemailer, graphile-worker and pg-boss of Node, and PyJWT and smtplib of Python.

```sh
benchmarks/services/compare.py --build     # builds, gets the other libraries, and measures
benchmarks/services/compare.py             # measures: about two minutes
benchmarks/services/compare.py tokens      # one part: tokens, mail or jobs
```

Jobs are done on SQLite, and on the servers that `PLUS_TEST_POSTGRES` and `PLUS_TEST_MYSQL` name. It makes and drops tables there, so only give it servers for tests.

## Redis, MongoDB and S3

`connectors/` reads and writes the servers that `PLUS_TEST_REDIS`, `PLUS_TEST_MONGO` and `PLUS_TEST_S3` name, next to ioredis, mongodb and @aws-sdk/client-s3 of Node, and redis-py, PyMongo and boto3 of Python.

```sh
benchmarks/connectors/compare.py --build     # builds, gets the other libraries, and measures
benchmarks/connectors/compare.py             # measures: about two minutes
benchmarks/connectors/compare.py redis       # one part: redis, mongo or s3
```

Only give it servers for tests: it writes there, and takes away what it wrote.

## Logs and archives

`programs/` writes a log of 300,000 lines, and packs and unpacks 2000 files, next to Go, Python, `zip` and `unzip`.

```bash
benchmarks/programs/compare.py --build
```

## Every function

`functions/` times some sixty functions, each on input of three sizes, and shows how the time grows. In a list of results, look
at the last column first: 1.0 is a time in proportion to the input, and 2 or more is a function that will be too slow for somebody.

```bash
scripts/dafny-plus.sh build benchmarks/functions -- --no-verify
export DOTNET_gcConcurrent=0                # as programs have it; with that of servers, collecting garbage hides how the time grows
benchmarks/functions/bin/functions          # all: about a minute
benchmarks/functions/bin/functions Json     # those with Json in their name
```

The columns are the name, the unit, the smallest size, nanoseconds for each unit at the three sizes, and the growth. A new function that
works on input of any length belongs in `functions/src/Functions.dfy`.
