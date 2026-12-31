# Plus.Compress

gzip, zlib and Brotli. Externs in `CompressExterns.cs`, over `System.IO.Compression`.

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
- Everything is in memory; there is no streaming version.

For responses and requests of a web server, see `Plus.Http.Compression`. The HTTP client unpacks responses by itself.

Tested by `tests/SysTests.dfy`: all formats and efforts, limits, and data cut at up to 40 places, or at every place when it is of zeros.
