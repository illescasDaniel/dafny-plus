// Externs of Plus.Zstd (Zstd.dfy), over ZstdSharp: zstd in C#, so there is nothing to install. Every method catches all exceptions.
// nuget: ZstdSharp.Port 0.8.8
namespace Plus {
  using DString = Dafny.ISequence<Dafny.Rune>;
  using DBytes = Dafny.ISequence<byte>;
  using Error = Plus.Compress._IError;
  using Unpacked = Std.Wrappers._IResult<Dafny.ISequence<byte>, Plus.Compress._IError>;
  using BigInteger = System.Numerics.BigInteger;

  public static class ZstdExterns {
    // Writing to memory does not fail; when there is no memory left the program ends, as anywhere else.
    public static DBytes Compress(DBytes bytes, BigInteger level) {
      using var compressor = new ZstdSharp.Compressor((int)level);
      // A sum of the content, as the program `zstd` writes it: without one, damage would not be seen.
      compressor.SetParameter(ZstdSharp.Unsafe.ZSTD_cParameter.ZSTD_c_checksumFlag, 1);
      return Interop.Own(compressor.Wrap(Interop.Read(bytes)).ToArray());
    }

    private static Unpacked Failed(Error error) { return Std.Wrappers.Result<DBytes, Error>.create_Failure(error); }

    public static Unpacked Decompress(DBytes bytes, BigInteger limit, BigInteger windowLog) {
      try {
        long most = limit > int.MaxValue - 100 ? int.MaxValue - 100 : (long)limit;
        var target = new System.IO.MemoryStream();
        var piece = new byte[1 << 16];
        using var unpacker = Through(new System.IO.MemoryStream(Interop.Read(bytes), false), (int)windowLog);
        for (int count; (count = unpacker.Read(piece, 0, piece.Length)) > 0; ) {
          if (target.Length + count > most) { return Failed(Plus.Compress.Error.create_TooLarge(limit)); }
          target.Write(piece, 0, count);
        }
        return Std.Wrappers.Result<DBytes, Error>.create_Success(Interop.Own(target.ToArray()));
      } catch (System.Exception e) {
        return Failed(Plus.Compress.Error.create_NotValid(Interop.ToDafny(e.Message)));
      }
    }

    public static Std.Wrappers._IResult<Plus.Files.ByteReader, Plus.Files._IError> Open(DString path, BigInteger windowLog) {
      return FilesExterns.OpenThrough(path, file => Through(file, (int)windowLog));
    }

    private static System.IO.Stream Through(System.IO.Stream packed, int windowLog) {
      // ZstdSharp takes no bytes at all for a file with nothing in it; but there is always a head.
      if (packed.CanSeek && packed.Length == 0) { throw new System.IO.InvalidDataException("there is nothing in it"); }
      var unpacker = new ZstdSharp.DecompressionStream(packed, leaveOpen: false);
      unpacker.SetParameter(ZstdSharp.Unsafe.ZSTD_dParameter.ZSTD_d_windowLogMax, windowLog);
      return unpacker;
    }
  }
}
