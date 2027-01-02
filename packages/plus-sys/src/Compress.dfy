// Plus.Compress: gzip, zlib, Brotli, and DEFLATE alone. Externs in CompressExterns.cs.
module Plus.Compress {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import Files

  datatype Format =
    // .gz files, and "gzip" in HTTP.
    | Gzip
    // RFC 1950, which HTTP calls "deflate".
    | Zlib
    // "br" in HTTP. Smaller than the others.
    | Brotli

  datatype Effort = Fast | Balanced | Smallest

  datatype Error =
    // There is more in it than the limit.
    | TooLarge(limit: nat)
    // The bytes are not of this format, or some are missing at the end.
    | NotValid(message: string)

  method {:extern "Plus.CompressExterns", "Compress"} CompressRaw(bytes: seq<uint8>, format: int, effort: int)
    returns (compressed: seq<uint8>)

  method {:extern "Plus.CompressExterns", "Decompress"} DecompressRaw(bytes: seq<uint8>, format: int, limit: nat)
    returns (r: Result<seq<uint8>, Error>)

  // The sum of 32 bits that is in gzip, zip and PNG files. It finds damage by accident, and no other: for that there is Plus.Hash.
  method {:extern "Plus.CompressExterns", "Crc32"} Crc32(bytes: seq<uint8>) returns (sum: uint32)

  function Number(format: Format): int {
    match format case Gzip => 0 case Zlib => 1 case Brotli => 2
  }

  method Compress(bytes: seq<uint8>, format: Format, effort: Effort := Balanced) returns (compressed: seq<uint8>) {
    compressed := CompressRaw(bytes, Number(format), match effort case Fast => 0 case Balanced => 1 case Smallest => 2);
  }

  // The opposite of Compress. A few bytes can become gigabytes, so there is always a limit; no more than that is
  // ever unpacked.
  method Decompress(bytes: seq<uint8>, format: Format, limit: nat) returns (r: Result<seq<uint8>, Error>)
    ensures r.Success? ==> |r.value| <= limit
  {
    r := DecompressRaw(bytes, Number(format), limit);
    if r.Success? && |r.value| > limit { return Failure(TooLarge(limit)); }
  }

  method {:extern "Plus.CompressExterns", "Inflate"} InflateRaw(bytes: seq<uint8>, limit: nat) returns (r: Result<seq<uint8>, Error>)

  // What is in gzip, zlib and zip files between their heads and sums: DEFLATE alone (RFC 1951). Or a piece of it that was made so that it can be read
  // without what is before it, as in dictzip files. Such a piece has no end of its own, so the end of the bytes is none of the errors here: what
  // could be unpacked until then is the result. Who knows how much it has to be, compares.
  method Inflate(bytes: seq<uint8>, limit: nat) returns (r: Result<seq<uint8>, Error>)
    ensures r.Success? ==> |r.value| <= limit
  {
    r := InflateRaw(bytes, limit);
    if r.Success? && |r.value| > limit { return Failure(TooLarge(limit)); }
  }

  method {:extern "Plus.CompressExterns", "Open"} OpenRaw(path: string, format: int) returns (r: Result<Files.ByteReader, Files.Error>)

  // A compressed file, to read what is in it in blocks: what is not read is not unpacked. When the file is damaged, or ends too early, Read says so at that place, as Files.Other.
  // There is no limit, so count what you read. Length is 0: nobody knows it before the end.
  method Open(path: string, format: Format := Gzip) returns (r: Result<Files.ByteReader, Files.Error>) {
    r := OpenRaw(path, Number(format));
  }
}
