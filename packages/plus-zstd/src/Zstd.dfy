// Plus.Zstd: Zstandard, the format of .zst files: RFC 8878. It is as small as gzip and much faster, or smaller. Externs in ZstdExterns.cs.
//
//   var packed := Zstd.Compress(bytes);
//   var back := Zstd.Decompress(packed, 10_000_000);          // never more than this
//   var reader :- Zstd.Open("words.tar.zst");                 // in pieces, for files of any size: Archive.ExtractSome reads it
module Plus.Zstd {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import Files
  import C = Compress

  type Error = C.Error

  // To unpack it, a program has to keep so many of the bytes before: the file says how many. 128 MiB is what the program `zstd` allows too.
  const UsualWindow: nat := 0x800_0000

  method {:extern "Plus.ZstdExterns", "Compress"} CompressRaw(bytes: seq<uint8>, level: int) returns (compressed: seq<uint8>)

  method {:extern "Plus.ZstdExterns", "Decompress"} DecompressRaw(bytes: seq<uint8>, limit: nat, windowLog: int) returns (r: Result<seq<uint8>, Error>)

  method {:extern "Plus.ZstdExterns", "Open"} OpenRaw(path: string, windowLog: int) returns (r: Result<Files.ByteReader, Files.Error>)

  // Smallest takes a second for a few megabytes.
  method Compress(bytes: seq<uint8>, effort: C.Effort := C.Balanced) returns (compressed: seq<uint8>) {
    compressed := CompressRaw(bytes, match effort case Fast => 1 case Balanced => 3 case Smallest => 19);
  }

  // The opposite of Compress, for one .zst file or several behind each other. TooLarge when there is more in it than `limit`; NotValid when it is damaged, when its end is missing, and when
  // it needs more than `window`.
  method Decompress(bytes: seq<uint8>, limit: nat, window: nat := UsualWindow) returns (r: Result<seq<uint8>, Error>)
    ensures r.Success? ==> |r.value| <= limit
  {
    r := DecompressRaw(bytes, limit, WindowLog(window));
    if r.Success? && |r.value| > limit { return Failure(C.TooLarge(limit)); }
  }

  // A .zst file, to read what is in it in blocks. No more than `window`, and a little, is in memory. When the file is damaged, or ends too early, Read says so at that place, as Files.Other.
  // There is no limit, so count what you read. Length is 0: nobody knows it before the end.
  method Open(path: string, window: nat := UsualWindow) returns (r: Result<Files.ByteReader, Files.Error>) {
    r := OpenRaw(path, WindowLog(window));
  }

  // zstd counts windows in powers of two, from 2^10 to 2^31: the largest one that is within `bytes`.
  function WindowLog(bytes: nat): (log: nat)
    ensures 10 <= log <= 31 && (1024 <= bytes ==> Power(log) <= bytes) && (log < 31 ==> bytes < Power(log + 1))
  { LogFrom(bytes, 31) }

  function LogFrom(bytes: nat, log: nat): (r: nat)
    requires 10 <= log <= 31 && (log < 31 ==> bytes < Power(log + 1))
    ensures 10 <= r <= log && (1024 <= bytes ==> Power(r) <= bytes) && (r < 31 ==> bytes < Power(r + 1))
  { if log == 10 || Power(log) <= bytes then log else LogFrom(bytes, log - 1) }

  function Power(n: nat): nat { if n == 0 then 1 else 2 * Power(n - 1) }
}
