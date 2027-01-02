# Plus.Archive

`.zip`, `.tar.gz` and `.tar`: from a folder, into a folder, or in memory. No externs of its own; the formats are in Dafny, and [Compress](Compress.md) does the packing.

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

All of this is in memory at once, so it is for hundreds of megabytes. Not read: zip archives with a password, with more than 65,534 entries, or beyond 4 GB; bzip2 and xz.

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
