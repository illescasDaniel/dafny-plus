# Changelog

## Unreleased

Nothing is published yet, so this is what the first release would have.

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
