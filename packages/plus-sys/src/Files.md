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
| `MoveNew(path, to)` | `Result<(), Error>` | as `Move`, but `AlreadyExists` when anything is at `to`, see below |
| `Copy(path, to)` | `Result<(), Error>` | a new file with the same bytes; `AlreadyExists` when anything is at `to`; nothing stays of it when it fails |
| `Delete(path)` | `Result<(), Error>` | a file, or an empty directory; `NotFound` when nothing is there |
| `DeleteFolder(path)` | `Result<(), Error>` | with all that is in it. A link in it goes away, and not what it leads to |
| `MakeTemporary()` | `Result<string, Error>` | a new empty folder that only this user can open. Delete it when it is not needed any more |
| `List(path)` | `Result<seq<string>, Error>` | entry names, sorted by code point |
| `Below(folder, pattern)` | `Result<seq<string>, Error>` | the paths of all files below a folder, `"src/a/Main.dfy"`, sorted; or those that a [pattern](../../plus-core/src/Glob.md) such as `"**/*.dfy"` stands for. Links are named and not followed, on Windows also junctions and disks that are mounted in a folder; pipes, sockets and devices are passed over. `PermissionDenied`, with its name, when this program may not look into one of the folders |
| `Reachable(folder, pattern)` | `Result<Found, Error>` | the same, for programs that go on then: `files`, and in `closed` the folders that were left out |
| `About(path)` | `Result<Info, Error>` | `size`, `modified` in milliseconds since 1970, `isDirectory`, `isExecutable`, `link`: where it leads, and `isOther`: a pipe, a socket or a device |
| `SetModified(path, milliseconds)`, `SetExecutable(path, isExecutable)` | `Result<(), Error>` | on Windows, whether a file can be run is a matter of its name |
| `Size(path)` | `Result<nat, Error>` | the bytes of a regular file, or of the one that a link leads to. `About` also says when it was changed, and of a link what the link itself is |
| `FreeSpace(path)` | `Result<nat, Error>` | bytes that this user can still write to the disk of `path`, which must exist |
| `RealPath(path)` | `Result<string, Error>` | from the root, links followed, `.` and `..` taken away; the last parts do not have to exist |
| `CanWriteTo(folder)` | `bool` | whether it is a folder in which this user can make files, as far as the system says now |
| `Measure(folder, extensions, skipped)` | `Result<Measured, Error>` | how many files are below a folder, and their bytes, see below |
| `CreateDirectory(path)` | `Result<(), Error>` | with missing parents; succeeds when it exists |
| `CreatePrivate(path)` | `Result<(), Error>` | the same, but only this user can look into what is new |
| `Hold(path)` | `Result<Option<Held>, Error>` | for one program at a time, see below |
| `OpenRead(path)` | `Result<Reader, Error>` | streaming of lines, see below |
| `OpenBytes(path)` | `Result<ByteReader, Error>` | streaming of bytes, see below |
| `OpenParts(path)` | `Result<PartReader, Error>` | any part of a file, see below |
| `OpenWrite(path)`, `OpenAppend(path)` | `Result<Writer, Error>` | streaming, see below |
| `OpenNew(path, onlyMine := true)` | `Result<Writer, Error>` | the same, for a file that must not be there yet: `AlreadyExists`, also for a link |
| `Pump(from, to, most := 1_048_576)` | `Result<nat, Error>` | from a `ByteReader` into a `Writer`, see below |

```dafny
datatype Error =
  | NotFound(path) | PermissionDenied(path) | AlreadyExists(path) | IsADirectory(path)
  | NotADirectory(path) | DirectoryNotEmpty(path) | InvalidText(path) | Closed(path)
  | InvalidPath(path) | Other(path, message)
```

Every error carries a path as it was given. `AlreadyExists` comes from `WriteNew`, `OpenNew`, `MoveNew` and `Copy`,
with the path that is taken.

**A full disk** is an `Other` with the message `Files.NoRoom`; ask with `Files.IsFull(error)`. It is also what you get when the quota of the user is reached. It is no case of its own in
`Error`, so that programs that match on all cases stay as they are.

## Nothing is replaced

`MoveNew` is for names that several can want at the same moment, such as uploads: on one disk, exactly one of them gets the name, and the others `AlreadyExists`. (`Move` with a test before it
does not do that.) On Linux it is `renameat2` with `RENAME_NOREPLACE`, on macOS `renamex_np`, on Windows `MoveFileEx`; where a file system cannot do that, `link` and then `unlink`, which
refuses as well. Two things are more than one step:

- **To another disk**, and where there are no links either, a file is copied to a new file at `to` and then deleted. The name is taken at once, but others can see a part of the file there
  while it is copied. A program that is stopped in the middle leaves that part.
- A **directory** does not move to another disk, nor on a file system that cannot rename without replacing (`Other`).

## Copies with progress

```dafny
var source :- Files.OpenBytes(path);               // in a method that returns Result<_, Files.Error>
var total := Files.Length(source);
var target :- Files.OpenNew(to, onlyMine := false);
var done := 0;
while true decreases * {
  var n := Files.Pump(source, target);             // at most 1 MiB
  if n.Failure? || n.value == 0 { break; }         // or the user does not want it any more
  done := done + n.value;
}
var _ := target.Close();
var _ := source.Close();                           // when it did not work: Files.Delete(to)
```

`Pump` moves the bytes without making a value of them. It gives `0` only at the end of what is read, and may give less than `most` before that. What `Write` had put into the writer comes first.
An error of reading carries the path of the reader, one of writing that of the writer. The reader can also be one of [`Compress.Open`](Compress.md), and the writer an entry of a zip that is
[written piece by piece](Archive.md#a-zip-piece-by-piece). On Linux a copy of 1 GB that is in memory takes about as long as with `cp`: 0.4 s.

## How much is there

`Measure` counts the regular files below a folder without making a list of their names: `Measured(files, bytes, matching, closed)`. `matching` is how many of the files end in one of the
`extensions` (`["jpg", "tar.gz"]`, without the dot, in any case of letters); `closed` how many folders below could not be looked into, whose files are missing. Folders whose names are in
`skipped` are left out. Links are not counted and not followed, but `folder` itself may be one.

## Where a path leads

`RealPath` follows each link on the way, also one that leads to nothing yet, and takes `..` from where that leads, as the system does. A link that leads around in a circle is `Other`. On
Windows `..` is taken as text first, which is what Windows does.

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
- What `Write` puts into the buffer of 64 KiB is written later: a full disk (`IsFull`) shows at a later `Write`, at `Flush` or at `Close`, and the text of that buffer is gone.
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

Not here yet: changing who can read a file.

Tested by `tests/SysTests.dfy`, `tests/FilesTests.dfy` and `tests/PartsTests.dfy`.
