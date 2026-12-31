// Plus.Compress: gzip, zlib and Brotli. Externs in CompressExterns.cs.
module Plus.Compress {
  import opened Std.Wrappers
  import opened Std.BoundedInts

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
}
