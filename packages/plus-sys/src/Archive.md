# Plus.Archive

`.zip`, `.tar.gz` and `.tar`: from a folder, into a folder, or in memory. The formats are in Dafny, and [Compress](Compress.md) does the packing; only the
[zip that is written piece by piece](#a-zip-piece-by-piece) has externs of its own, in `ArchiveExterns.cs`.

```dafny
var made := Archive.Create("notes.zip", "notes");          // Result<(), string>; the folder, or one file
var done := Archive.Extract("notes.zip", "out");           // the kind is seen at the first bytes

var entries := Archive.Unpack(bytes);                      // Result<seq<Archive.Entry>, string>
var bytes := Archive.Pack([Archive.File("a.txt", "hello")], Archive.Zip);
```

An `Entry` is `File(name, bytes, modified, isExecutable)`, `Folder(name, modified)` or `Link(name, target, modified)`, as in [Tar](../../plus-core/src/Tar.md). `modified` is in seconds since 1970.

**Safe with archives of strangers.**

- No name leads out of the folder: `../../etc/passwd` is refused, and `Unpack` ensures it (`Tar.IsSafe`).
- Links can lead anywhere, so `Extract` makes none: it refuses an archive that has some, or passes over them with `withoutLinks := true`.
- Links that are in the folder already are not followed. A file replaces one with its name, and a link in the place of a folder is `Failure`. This does not help against another program that makes links there at the same moment.
- `limit` is how much there can be in it, unpacked: 1 GB when not said. A small file that would become a huge one is `Failure`, also when it is one file with many names.
- Checksums are compared, so a damaged archive is `Failure` as well. A plain `.tar` has them only for its names, and not for the content.

`Create` keeps the links of a folder as links. It passes over pipes, sockets and devices, and over the archive itself when that is in the folder. A name that cannot be used on every system, as with a `\` or a line break, is `Failure`.

Names in a `.zip` are UTF-8, or in the letters of the first PCs (code page 437) when they are no UTF-8 and the archive does not say that they are. In a `.tar` they are UTF-8, and others are `Failure`.

Files that are there already are replaced by new ones: other names of the old file, and links to it, keep what they had. When the disk is full, or something else goes wrong half-way, the files that were written stay.

`Pack`, `Unpack`, `Create` and `Extract` have all of it in memory at once, so they are for hundreds of megabytes. Not read: zip archives with a password, with more than 65,534 entries, or beyond 4 GB; bzip2 and xz.

## A zip piece by piece

For a zip that is too large for memory, or to show how far it is. `CreateZip` makes a new file; each `AddEntry` gives a [`Files.Writer`](Files.md#copies-with-progress) for one file in it.

```dafny
var zip :- Archive.CreateZip("photos.zip");                          // in a method that returns Result<_, Files.Error>
var about :- Files.About(path);
var source :- Files.OpenBytes(path);
var entry :- Archive.AddEntry(zip, "2024/photo.jpg", Some(about.modified), compressed := false);
while true decreases * {
  var n :- Files.Pump(source, entry);                                // at most 1 MiB; stop here when nobody wants it any more: zip.Discard()
  if n == 0 { break; }
}
var _ := source.Close();
var _ :- entry.Close();
var _ :- zip.Close();                                                // or zip.Discard(): the file is deleted
```

| | |
|---|---|
| `CreateZip(path)` | `Result<ZipWriter, Files.Error>`; `AlreadyExists` when something is there |
| `AddEntry(zip, name, modified := None, compressed := true)` | `Result<Files.Writer, Files.Error>`; `modified` in milliseconds since 1970 |
| `zip.Close()` | `Result<(), Files.Error>`: the zip is whole, or it is gone |
| `zip.Discard()` | the file is deleted |

- Of any size and with any number of files (zip64). Only the list of the names is in memory.
- `compressed := false` stores the bytes as they are: right for photos, films and other zips, and much faster.
- Names are UTF-8, with `/` between folders. A name that `Tar.IsSafe` refuses (`..`, `/` in front, `\`, a line break, `C:`) is `InvalidPath`: no unpacker has to deal with it.
  The same name twice makes two entries. There are no entries for folders, so no empty folders.
- The time of an entry is the time of the clock here, as zip has it: in steps of two seconds, from 1980 to 2107.
- An entry ends with `Close` of its writer, or else with the next `AddEntry` or with `zip.Close()`. Close it to hear whether it was written.
- When an entry could not be written, as with a full disk (`Files.IsFull`), `zip.Close()` fails and deletes the file, also when the program went on.
- The file is one that everybody can read who can read what the system makes.

Tested by `tests/ZipTests.dfy`, with 70,000 files; tried by hand with `zipfile` of Python and `unzip` on a file of 4.2 GB. `Unpack` of this module reads it as far as it reads any zip: not beyond 4 GB, and not more than 65,534 files.

## Some files of a large archive

`ExtractSome` goes through a `.tar` of any size once, and writes only the files that you want. A piece of it is in memory at a time.

```dafny
var reader :- Compress.Open("words.tar.gz");               // or Files.OpenBytes for a .tar, or Zstd.Open for a .tar.zst
var wanted := (name: string) => if Archive.EndsWith(name, ".idx") then Some("words.idx") else None;
var written := Archive.ExtractSome(reader, "out", wanted, limit := 2_000_000_000, mostOfFile := 500_000_000);
var _ := reader.Close();                                   // Result<seq<Archive.Written>, string>: name, file and size of each
```

- `wanted` says for the name of each file in the archive its name below the folder, or `None`.
- `limit` is for the whole archive, unpacked, with all that nobody wants; `mostOfFile` is for one file that is wanted.
- A name that is not safe, a link or a device, or damage anywhere is `Failure`, also where nobody wants the file; and so are two files for one place. (Where a disk takes `A.txt` and `a.txt` for the same, the second of these replaces the first.) **No file that it wrote is left then**, but it writes while it reads: let it write into a new folder, and use the files when it is done.

Proved: there is an archive, no larger than the limit, in which `Tar.Read` finds files, and those of them that are wanted are exactly what it has written, in their order, with their sizes and below the folder (`IsExtracted`).
That this archive is the one that the reader gave is proved inside, of all bytes that `Read` returned. That the content on the disk is that of the archive is tested.

Tested with the program `tar` in both directions, and next to the `zipfile` and `tarfile` of Python. It packs a little faster than `zip` does: [measured](../../../docs/benchmarks.md#logs-and-archives).
