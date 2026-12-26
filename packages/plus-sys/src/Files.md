# Plus.Files

Files and directories. Externs in `FilesExterns.cs`. Paths are plain strings; build them with
`Plus.Path`.

```dafny
import Plus.Files

var text := Files.ReadText("notes.txt");          // Result<string, Files.Error>
match text {
  case Success(t) => ...
  case Failure(NotFound(path)) => ...
  case Failure(error) => ...
}
var w := Files.WriteText("out.txt", "hello\n");   // Result<(), Files.Error>
```

| Method | Result | Notes |
|---|---|---|
| `ReadText(path)` | `Result<string, Error>` | strict UTF-8 (`InvalidText` otherwise); a byte order mark is dropped |
| `ReadBytes(path)` | `Result<seq<uint8>, Error>` | |
| `WriteText(path, text)`, `WriteBytes(path, bytes)` | `Result<(), Error>` | creates or replaces; UTF-8 without byte order mark |
| `Append(path, text)` | `Result<(), Error>` | creates the file when missing |
| `Exists(path)`, `IsDirectory(path)` | `bool` | `false` when it cannot be found out |
| `Delete(path)` | `Result<(), Error>` | a file, or an empty directory; `NotFound` when nothing is there |
| `List(path)` | `Result<seq<string>, Error>` | entry names, sorted by code point |
| `CreateDirectory(path)` | `Result<(), Error>` | with missing parents; succeeds when it exists |
| `OpenRead(path)` | `Result<Reader, Error>` | streaming, see below |
| `OpenWrite(path)`, `OpenAppend(path)` | `Result<Writer, Error>` | streaming, see below |

```dafny
datatype Error =
  | NotFound(path) | PermissionDenied(path) | AlreadyExists(path) | IsADirectory(path)
  | NotADirectory(path) | DirectoryNotEmpty(path) | InvalidText(path) | Closed(path)
  | InvalidPath(path) | Other(path, message)
```

Every error carries the path as it was given. `AlreadyExists` is declared for later operations
(exclusive create, rename); nothing returns it yet.

## Streaming

For files that should not be held in memory as a whole:

```dafny
var source :- Files.OpenRead(path);     // in a method that returns Result<_, Files.Error>
while true decreases * {
  var line :- source.ReadLine();        // Option<string>; None at end of file
  if line.None? { break; }
  ...
}
var _ := source.Close();
```

- `Reader.ReadLine()` / `Reader.Close()`; `Writer.Write(text)` / `Writer.Flush()` / `Writer.Close()`.
- Lines end at `\n` or `\r\n`. Reading is strict UTF-8 (`InvalidText`).
- Nothing closes a `Reader` or `Writer` automatically, and the verifier does not track whether it is
  open: using one after `Close` returns `Closed(path)`. Closing twice is fine.
- `Reader` and `Writer` are extern classes: their C# halves are `partial class`es in namespace
  `Plus.Files`, at the end of `FilesExterns.cs`.

Trusted contract (`{:axiom}` on the extern): a line returned by `Reader.ReadLine` contains no `'\n'`.

Not here yet: rename/move, copy, recursive delete, metadata (size, modification time), temporary
files, streaming of bytes.

Tested by `tests/SysTests.dfy`.
