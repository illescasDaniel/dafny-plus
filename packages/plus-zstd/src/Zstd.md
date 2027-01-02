# Plus.Zstd

[Zstandard](https://www.rfc-editor.org/rfc/rfc8878): `.zst` files, in memory and in pieces. As small as gzip and several times faster, or smaller. Externs in `ZstdExterns.cs`, over [ZstdSharp](https://github.com/oleg-st/ZstdSharp), which is zstd in C#: there is nothing to install.

```dafny
var packed := Zstd.Compress(bytes);                            // the content of a .zst file
var back := Zstd.Decompress(packed, 10_000_000);               // Result<seq<uint8>, Zstd.Error>, never more than this
var reader := Zstd.Open("words.tar.zst");                      // Result<Files.ByteReader, Files.Error>, for files of any size
```

- `Compress(bytes, effort)` takes the efforts of [Compress](../../plus-sys/src/Compress.md): `Fast`, `Balanced` when not said, `Smallest`. They are the levels 1, 3 and 19 of the program `zstd`. It adds a sum of the content, so damage is seen.
- **`Decompress` always has a limit.** `r.Success? ==> |r.value| <= limit` is proved. `TooLarge(limit)` when there is more; `NotValid(message)` when it is damaged, when its end is missing, or when bytes that are no zstd are behind it. Several packed texts one after the other are one, as for `unzstd`.
- `window`: how much memory the file can ask for. To unpack it, a program has to keep that many of the bytes before, and a file of strangers can say a gigabyte. 128 MiB when not said, which is what the program `zstd` allows; `NotValid` for files that want more.
- What `Open` gives is a `Files.ByteReader`: `Read(most)` and `Close()`. A file that is damaged, or ends too early, is `Files.Other` at that place, so what was read before it is there already. There is no limit, so count what you read, as [`Archive.ExtractSome`](../../plus-sys/src/Archive.md#some-files-of-a-large-archive) does.
- A file without a sum (`zstd --no-check`, or what some other programs make) is read too, and then damage inside of it may not be seen. For files from the network, compare a [hash](../../plus-sys/src/Hash.md).
- Not here: dictionaries of zstd, and writing in pieces.

Tested by `tests/ZstdTests.dfy`: all efforts, limits, windows, several texts in one file, and data that is cut at every place or changed. Archives of up to 142 MB that the program `zstd` has made were unpacked to the same files as by `tar`.
