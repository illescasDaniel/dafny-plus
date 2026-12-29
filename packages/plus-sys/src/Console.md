# Plus.Console

Standard input, output and error. Externs in `ConsoleExterns.cs`.

```dafny
import Plus.Console
import opened Std.Wrappers

method Main() decreases * {
  while true decreases * {
    var read := Console.ReadLine();            // Result<Option<string>, Console.Error>
    if read.Failure? || read.value.None? { break; }   // None: end of input
    var _ := Console.WriteLine("> " + read.value.value);
  }
}
```

| Method | Result | Notes |
|---|---|---|
| `ReadLine()` | `Result<Option<string>, Error>` | without `\n` / `\r\n`; `Success(None)` at end of input |
| `ReadAll()` | `Result<string, Error>` | everything up to end of input |
| `ReadBytes(maxCount)` | `Result<seq<uint8>, Error>` | 1 to `maxCount` bytes; empty at end of input |
| `ReadAllBytes()` | `Result<seq<uint8>, Error>` | |
| `Write(text)`, `WriteLine(text)` | `Result<(), Error>` | standard output, UTF-8 |
| `WriteBytes(bytes)` | `Result<(), Error>` | standard output, raw; written through at once, so a failure shows here |
| `WriteError(text)`, `WriteErrorLine(text)` | `Result<(), Error>` | standard error, unbuffered |
| `Flush()` | `Result<(), Error>` | |

`datatype Error = Closed | IoError(message: string)`

Behaviour worth knowing:

- **Text input is decoded leniently**: ill-formed UTF-8 becomes U+FFFD. To be strict, read bytes and
  use `Plus.Utf8.Decode`.
- All `Read*` methods share one buffer and can be mixed.
- **Output buffering** follows the C convention: written through at once on a terminal, buffered
  (64 KiB) when standard output is a file or pipe. The buffer is flushed by `Flush`, before a read
  from standard input, before `WriteError`, by `Plus.Env.Exit`, and when the program ends. `print`
  shares the buffer once any `Write*` has been called, so their order is kept.
- A `Write` whose text stays in the buffer is a `Success`. When some output could not be written, for example on a full disk, the program says so on
  standard error when it ends, and its exit code is 1 instead of 0, whether or not the program looked at the results of `Write` and `Flush`. What could not be
  written is gone, and a second `Flush` succeeds.
- When whoever reads the output has left (`program | head -1`), `Write` is a `Failure`, once the buffer is full. A program that goes on until its input ends has to
  stop then: nothing else stops it. At the end of the program this is no error.
- `print` cannot say that it failed. The program goes on, and its exit code says it in the end.
- Results must be bound: `var _ := Console.Write(..)` to ignore a failure, `var _ :- Console.Write(..)`
  to propagate it from a method that returns a `Result`, or `var _ :- expect Console.Write(..)` to halt.

Trusted contracts (`{:axiom}` on the extern): a line returned by `ReadLine` contains no `'\n'`;
`ReadBytes` returns at most `maxCount` bytes.

Tested by `tests/SysTests.dfy` (output only) and by the programs in `examples/` (input).
