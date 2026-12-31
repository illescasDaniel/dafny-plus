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
- Links can lead anywhere, so `Extract` makes none: it refuses an archive that has some, or passes over them with `withoutLinks := true`. `Create` keeps the links of a folder as links.
- `limit` is how much there can be in it, unpacked: 1 GB when not said. A small file that would become a huge one is `Failure`.
- Checksums are compared, so a damaged archive is `Failure` as well.

Files that are there already are replaced. When the disk is full, or something else goes wrong half-way, the files that were written stay.

Everything is in memory at once, so this is for hundreds of megabytes. Not read: zip archives with a password, with more than 65,534 entries, or beyond 4 GB; bzip2 and xz.

Tested with the program `tar` in both directions, and next to the `zipfile` and `tarfile` of Python. It packs a little faster than `zip` does: [measured](../../../docs/benchmarks.md#logs-and-archives).
