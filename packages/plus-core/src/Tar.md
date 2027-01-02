# Plus.Tar

Files and folders as one sequence of bytes, as `tar` writes them. Pure Dafny. With gzip around it, or with files on disk: [Archive](../../plus-sys/src/Archive.md).

```dafny
var bytes := Tar.Write([Tar.Folder("notes"), Tar.File("notes/a.txt", Utf8.Encode("hello"), modified := 1767177900)]);
var entries := Tar.Read(bytes);          // Result<seq<Tar.Entry>, string>
```

`Entry` is `File(name, bytes, modified, isExecutable)`, `Folder(name, modified)` or `Link(name, target, modified)`; `modified` is in seconds since 1970. Names can have any length. It reads what GNU tar, BSD tar and Python write, and passes over devices and pipes.
Owners and other rights are not kept.

`Failure` when a name leads out of the folder or cannot be used on every system, a sum is wrong, the zeros at the end are missing, a name is not UTF-8, or a file is packed in a way of its own, such as one with holes.
A file can have more names, and each is a `File` with the same bytes. All together have at most `limit` bytes, 1 GB when not said: `Tar.Read(bytes, limit)`. A link's `target` can be anything: look at it before you follow it.

## Proved

| | Statement |
|---|---|
| `ReadWrite` | `Read(Write(entries)) == Success(entries)`, for names of up to 100 bytes, times until 2242, and files below 8 GB. Longer names are tested |
| `Read` | every name `IsSafe`: below the folder in which it is unpacked, on every system |
| `OneRound`, `FollowsToTheEnd` | a program that reads 512 bytes at a time, as `Archive.ExtractSome` does, and keeps of them only what it needs, sees the same files as `Read` does with all of them in memory |
