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
| `Replace(path, bytes)` | `Result<(), Error>` | creates or replaces as a whole: nobody finds half of it, and several writers do not mix, see below |
| `WriteNew(path, bytes)` | `Result<(), Error>` | `AlreadyExists` when something is there; only this user can read it, not on Windows, where the folder decides |
| `Append(path, text)` | `Result<(), Error>` | creates the file when missing; on Linux whole, also when others append to the file at the same time |
| `Exists(path)`, `IsDirectory(path)` | `bool` | `false` when it cannot be found out, and for a link that leads nowhere |
| `Move(path, to)` | `Result<(), Error>` | replaces a file that is at `to`; on one disk nobody ever finds half of a file. To write a file in that way there is `Replace` |
| `Delete(path)` | `Result<(), Error>` | a file, or an empty directory; `NotFound` when nothing is there |
| `DeleteFolder(path)` | `Result<(), Error>` | with all that is in it. A link in it goes away, and not what it leads to |
| `MakeTemporary()` | `Result<string, Error>` | a new empty folder that only this user can open. Delete it when it is not needed any more |
| `List(path)` | `Result<seq<string>, Error>` | entry names, sorted by code point |
| `Below(folder, pattern)` | `Result<seq<string>, Error>` | the paths of all files below a folder, `"src/a/Main.dfy"`, sorted; or those that a [pattern](../../plus-core/src/Glob.md) such as `"**/*.dfy"` stands for. Links are named and not followed, on Windows also junctions and disks that are mounted in a folder; pipes, sockets and devices are passed over. `PermissionDenied`, with its name, when this program may not look into one of the folders |
| `Reachable(folder, pattern)` | `Result<Found, Error>` | the same, for programs that go on then: `files`, and in `closed` the folders that were left out |
| `About(path)` | `Result<Info, Error>` | `size`, `modified` in milliseconds since 1970, `isDirectory`, `isExecutable`, `link`: where it leads, and `isOther`: a pipe, a socket or a device |
| `SetModified(path, milliseconds)`, `SetExecutable(path, isExecutable)` | `Result<(), Error>` | on Windows, whether a file can be run is a matter of its name |
| `CreateDirectory(path)` | `Result<(), Error>` | with missing parents; succeeds when it exists |
| `CreatePrivate(path)` | `Result<(), Error>` | the same, but only this user can look into what is new |
| `Hold(path)` | `Result<Option<Held>, Error>` | for one program at a time, see below |
| `OpenRead(path)` | `Result<Reader, Error>` | streaming of lines, see below |
| `OpenBytes(path)` | `Result<ByteReader, Error>` | streaming of bytes, see below |
| `OpenParts(path)` | `Result<PartReader, Error>` | any part of a file, see below |
| `OpenWrite(path)`, `OpenAppend(path)` | `Result<Writer, Error>` | streaming, see below |

```dafny
datatype Error =
  | NotFound(path) | PermissionDenied(path) | AlreadyExists(path) | IsADirectory(path)
  | NotADirectory(path) | DirectoryNotEmpty(path) | InvalidText(path) | Closed(path)
  | InvalidPath(path) | Other(path, message)
```

Every error carries the path as it was given. Only `WriteNew` returns `AlreadyExists`.

## As a whole

`Replace` is for files that others read, or that have to be right after a crash: settings, caches, downloads. It writes a file with a name that nobody can guess next to `path`, waits
until it is on the disk, and moves it over `path`. When something fails, that file is deleted and the old one is still there; only a program that is stopped in the middle leaves
it, as `.part...`. Three things to know:

- The file is a new one that only this user can read (`0600`), also when the old one was for everybody, and not on Windows. A program for others too is made with `SetExecutable`.
- A link at `path` is replaced, and not the file that it leads to.
- On Windows it can fail with `PermissionDenied` while somebody has the old file open. Then the old one stays.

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

- `Reader.ReadLine()` / `Reader.Close()`; `Writer.Write(text)` / `Writer.WriteBytes(bytes)` / `Writer.Flush()` / `Writer.Close()`.
- `ByteReader.Read(most)` / `ByteReader.Close()`: at least one byte and at most `most` (65536 when not said, 1 MiB in any
  case), and `[]` at end of file. `Length(reader)` is the size of the file.
- What is in a compressed file comes from a `ByteReader` too, without being unpacked as a whole: [`Compress.Open`](Compress.md).
- Lines end at `\n` or `\r\n`. Reading is strict UTF-8: a line that is none is `InvalidText`, and the next one can still be read. A byte
  order mark at the start of the file is left out. Files in UTF-16 are not recognized.
- What `Write` puts into the buffer of 64 KiB is written later: a full disk shows at a later `Write`, at `Flush` or at `Close`, and the text of that buffer is gone.
  **Close every `Writer`:** what is still in the buffer when the program ends is lost.
- Several can append to one file with `OpenAppend`, but where a buffer is full, a line can have another one in its middle. `Flush` after each line, or `Append`.
- `..` leads where the system says, also after a link. Names of files that are not UTF-8 are listed with U+FFFD in place of what is wrong, and cannot be used.
- Nothing closes a `Reader` or `Writer` automatically, and the verifier does not track whether it is
  open: using one after `Close` returns `Closed(path)`. Closing twice is fine.
- `Reader`, `ByteReader`, `PartReader` and `Writer` are extern classes: their C# halves are `partial class`es in namespace
  `Plus.Files`, at the end of `FilesExterns.cs`.

## Any part of a file

```dafny
var file :- Files.OpenParts("words.idx");     // in a method that returns Result<_, Files.Error>
var size := Files.LengthOf(file);
var some :- file.ReadAt(1_000_000, 4096);     // 4096 bytes, or as many as there are up to the end: behind it, none
var _ := file.Close();
```

For large files with an index. There is no place where it is, so several threads can read from the same one at the same time.

## One at a time

```dafny
var held :- Files.Hold("work.lock");     // None: somebody else has it
if held.None? { return Failure(Busy); }
...
held.value.Release();
```

No other `Hold` gets this file meanwhile, in this program or another one, and a program that crashes does not leave it behind. The file itself stays there: that it exists means
nothing. Only for programs that ask in the same way. Some network drives have no such locks, and then everybody gets it: whoever must know can `Hold` its own file a second time.

Trusted contract (`{:axiom}` on the extern): a line returned by `Reader.ReadLine` contains no `'\n'`.

Not here yet: copying a file, and changing who can read it.

Tested by `tests/SysTests.dfy` and `tests/PartsTests.dfy`.
