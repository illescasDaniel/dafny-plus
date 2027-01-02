Verified packages that make Dafny usable for everyday programs, and a tool that builds them into one native executable. What is new: [changes](https://github.com/illescasDaniel/dafny-plus/blob/vVERSION/CHANGELOG.md).

For **Linux x64** and **Dafny 4.11.0**. Other platforms are untested, but for the windows of plus-desktop, which are also tried on Windows and macOS: `dafny-plus build --source` writes the project to compile there. Names and signatures can still change.

## Files

| | |
|---|---|
| `dafny-plus-VERSION-linux-x64.tar.gz` | everything for a project: the 24 packages, five templates, the documents, and the `dafny-plus` tool already built |
| `dafny-plus.VERSION.nupkg` | only the tool, for `dotnet tool install` |
| `SHA256SUMS` | the hashes of both |

## Start

Needs `curl`, `unzip`, clang or gcc, and the zlib headers. The setup script puts the .NET SDK, Dafny and [`lem`](https://lemmata.sh) into `~/.cache/dafny-plus/tools`, and changes nothing else.

```bash
curl -LO https://github.com/illescasDaniel/dafny-plus/releases/download/vVERSION/dafny-plus-VERSION-linux-x64.tar.gz
```

```bash
tar xzf dafny-plus-VERSION-linux-x64.tar.gz && cd dafny-plus-VERSION-linux-x64
```

```bash
scripts/setup.sh && source ~/.cache/dafny-plus/tools/env.sh
```

```bash
scripts/new-project.sh service ~/notes      # a REST service with SQLite; or: program, page, desktop, desktop-react
```

The README of the new project goes on from there. Keep the unpacked folder: projects use the packages in it by path.

Only the tool, in a project that already has the packages, with the `.nupkg` in `~/Downloads`:

```bash
dotnet new tool-manifest && dotnet tool install dafny-plus --version VERSION --add-source ~/Downloads
```

## The packages

- **plus-core**: text, JSON, TOML, CSV, URLs, dates, sorting, arguments of programs
- **plus-regex**, **plus-formats**: regular expressions; YAML, XML, HTML and Markdown
- **plus-unicode**: normal forms, comparing without capital letters, and kinds of characters, in all scripts
- **plus-sys**: console, files, environment, time, other programs, settings, logs, terminal, archives, hashes, connections
- **plus-crypto**: passwords, encryption, signatures, signed tokens (JWT), codes of an authenticator app
- **plus-mail**: e-mail with HTML and files
- **plus-http**, **plus-http-server**: client and server, WebSockets, sessions, rate limits
- **plus-desktop**: windows with a page in the web view of the system
- **plus-rest**, **plus-web**: REST services with OpenAPI and tools for language models (MCP)
- **plus-ui**: web pages from functions with hooks
- **plus-test**, **plus-ui-test**: tests of services and of pages as given, when, then
- **plus-db** with **plus-sqlite**, **plus-postgres**, **plus-mysql**: typed tables, queries, transactions, migrations, jobs for later
- **plus-redis**, **plus-mongo**, **plus-s3**: Redis and Valkey, MongoDB, files in S3 and what speaks like it
- **plus-zstd**, **plus-stardict**: `.zst` files; dictionaries in the format of StarDict

What is proved, and what is taken on trust: [proofs and trust](https://github.com/illescasDaniel/dafny-plus/blob/vVERSION/docs/proofs-and-trust.md).

Nothing is in the Lemmata registry or on NuGet yet.
