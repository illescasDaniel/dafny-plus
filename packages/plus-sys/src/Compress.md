# Plus.Compress

gzip, zlib and Brotli; the DEFLATE that is in them. Externs in `CompressExterns.cs`, over `System.IO.Compression`.

```dafny
import Plus.Compress

var packed := Compress.Compress(bytes, Compress.Gzip);                    // seq<uint8>; the content of a .gz file
var back := Compress.Decompress(packed, Compress.Gzip, 10_000_000);       // Result<seq<uint8>, Compress.Error>
```

- `Format = Gzip | Zlib | Brotli`; `Effort = Fast | Balanced | Smallest`, `Balanced` when not said.
- **`Decompress` always has a limit**, since a few kilobytes can become gigabytes. No more than that is ever unpacked, and
  `r.Success? ==> |r.value| <= limit` is proved. `TooLarge(limit)` when there is more.
- `NotValid(message)` when the bytes are of another format, or when some are missing at the end. .NET takes data that was
  cut off for complete; this module checks the end itself. Data that was cut can also give `TooLarge`.
- Several gzip files one after the other are one, as for `gunzip`. Any other bytes after the end are `NotValid`, except for what happens to end like such a file (its length, or its checksum): those are ignored.
  Cut in the second of them, it is `NotValid` too.
- `Crc32(bytes)` is the sum in gzip, zip and PNG files. It finds accidents, and nobody who changes bytes on purpose: for that there is [Hash](Hash.md).
- `Inflate(bytes, limit)` is for DEFLATE alone, without a head and a sum, as it is inside of zip, PNG and dictzip files. Its `Success` is what could be read: that nothing is missing, and that the bytes are
  those that somebody packed, only a length and a sum say, so compare them with those of the format that it is in.

**Files of any size**, in pieces:

```dafny
var reader :- Compress.Open("words.tar.gz");               // Result<Files.ByteReader, Files.Error>
var block := reader.Read(65_536);                          // as from Files.OpenBytes
```

A file that is damaged, or ends too early, is `Files.Other` at that place, so what was read before it is there already; one with nothing in it is `Files.Other` at `Open`.
Bytes behind the end that are of no such format are passed over, other than in `Decompress`. There is no limit, so count what you read, as `Archive.ExtractSome` does.

Zstandard, `.zst`, is in [plus-zstd](../../plus-zstd/README.md).

For responses and requests of a web server, see `Plus.Http.Compression`. The HTTP client unpacks responses by itself.

Tested by `tests/PartsTests.dfy`, and by `tests/SysTests.dfy`: all formats and efforts, limits, and data cut at up to 40 places, or at every place when it is of zeros.
