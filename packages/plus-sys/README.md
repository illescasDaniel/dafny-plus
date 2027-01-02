<p align="center"><img src="../../assets/icon.svg" alt="dafny-plus icon" width="64" height="64"></p>

<h1 align="center">plus-sys</h1>

<p align="center"><b>Files, console, clock, processes and the rest of the operating system, without exceptions.</b></p>

<p align="center">
  <img alt="Dafny with C# externs" src="https://img.shields.io/badge/Dafny-with%20C%23%20externs-c9552a">
  <img alt="Needs plus-core" src="https://img.shields.io/badge/needs-plus--core-4d6b65">
</p>

<p align="center"><img src="../../assets/plus-sys.svg" alt="Your program calls a Dafny method with a contract, which calls a few lines of C#, which call .NET. What comes back is a Result, never an exception." width="880"></p>

Dafny can print, and read a whole file. This package adds what else a program does with the machine it runs on. Every call that can fail
returns a `Result`, and the errors are values that you can match.

```dafny
method CopyUpper(from: string, to: string) returns (r: Result<(), Files.Error>) {
  var text :- Files.ReadText(from);                          // :- hands a failure on
  r := Files.WriteText(to, Text.ToUpperAscii(text));
}

method Commit() returns (hash: Option<string>) {
  var r := Process.Run("git", ["rev-parse", "HEAD"], Process.Defaults);     // no shell: arguments stay arguments
  if r.Success? && r.value.Succeeded() { hash := r.value.StdoutText().ToOption(); } else { hash := None; }
}
```

State that threads share can carry a promise. Whoever changes it must keep it, whoever reads it can rely on it:

```dafny
type Counter = c: Shared.Cell<int> | forall n :: c.Holds(n) <==> n >= 0 witness *

var visits: Counter := Shared.Create((n: int) => n >= 0, 0);
var before := visits.Update((n: int) => (n + 1, n));         // one at a time; n - 1 would not verify
```

## Modules

| | |
|---|---|
| [Console](src/Console.md) | lines, text and bytes from standard input; output and errors |
| [Files](src/Files.md) | text and bytes, whole, as a stream or any part of a file; folders, and files by patterns |
| [Env](src/Env.md) · [Clock](src/Clock.md) | arguments, variables, exit code; time and sleep |
| [Process](src/Process.md) | other programs, with input, limits for their time and their output, and a way to stop them |
| [Random](src/Random.md) · [Hash](src/Hash.md) · [Compress](src/Compress.md) | bytes, UUIDs, a seeded generator; SHA-256 and HMAC; gzip, zlib, Brotli and DEFLATE |
| [Settings](src/Settings.md) | from a file, the environment and the command line into your own datatype |
| [Log](src/Log.md) | lines with levels and values, for people or as JSON |
| [Terminal](src/Terminal.md) | colours, tables, progress, questions, passwords |
| [Archive](src/Archive.md) | zip, tar and tar.gz, safe with archives of strangers; single files of a tar of any size |
| [Zones](src/Zones.md) | time zones by name |
| [Tcp](src/Tcp.md) | connections as bytes, with or without TLS |
| [Caches](src/Caches.md) · [Retry](src/Retry.md) | what was found lately; once more, a little later |
| [TestReport](src/TestReport.md) | what tests that are scenarios print |
| [Shared](src/Shared.md) · [Parallel](src/Parallel.md) | a value that threads share, with a promise; several things at once |

## Why it is like this

- **Little to trust.** For each module a small `*Externs.cs` next to it, and only a few contracts that go beyond the types of the results:
  "a line contains no line break", for instance. [The whole list](../../docs/proofs-and-trust.md#contracts-taken-on-trust).
- **Errors are data.** `NotFound(path)` and not a text, so the compiler tells you which cases you forgot.
- **Limits against surprises.** Unpacking takes the largest size that you accept, and `Process` can have one for the time and one for the output.
- **Not here:** output of a program while it runs, but for lines (`Process.Talk`). `Process` was only tried on Linux. Passwords and encryption are in
  [plus-crypto](../plus-crypto/README.md), and Zstandard in [plus-zstd](../plus-zstd/README.md).

---

Part of [dafny-plus](../../README.md) · [What is proved and what is trusted](../../docs/proofs-and-trust.md) · [All documents](../../docs/INDEX.md)
