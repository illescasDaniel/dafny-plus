// Externs of Plus.Compress (Compress.dfy), over System.IO.Compression.
namespace Plus {
  using DBytes = Dafny.ISequence<byte>;
  using Error = Plus.Compress._IError;
  using Unpacked = Std.Wrappers._IResult<Dafny.ISequence<byte>, Plus.Compress._IError>;

  public static class CompressExterns {
    // Without this, .NET takes compressed data that ends in the middle for complete. It looks at this once in a program, before the first time that it unpacks something.
    [System.Runtime.CompilerServices.ModuleInitializer]
    internal static void RefuseWhatIsCutOff() { System.AppContext.SetSwitch("System.IO.Compression.UseStrictValidation", true); }

    private static readonly uint[] Sums = MakeSums();
    private static uint[] MakeSums() {
      var sums = new uint[256];
      for (uint i = 0; i < 256; i++) {
        uint sum = i;
        for (int k = 0; k < 8; k++) { sum = (sum & 1) != 0 ? 0xEDB88320 ^ (sum >> 1) : sum >> 1; }
        sums[i] = sum;
      }
      return sums;
    }

    public static uint Crc32(DBytes bytes) {
      uint sum = uint.MaxValue;
      foreach (byte b in Interop.Read(bytes)) { sum = Sums[(byte)(sum ^ b)] ^ (sum >> 8); }
      return ~sum;
    }

    // Writing to memory does not fail; when there is no memory left the program ends, as anywhere else.
    public static DBytes Compress(DBytes bytes, System.Numerics.BigInteger format, System.Numerics.BigInteger effort) {
      var target = new System.IO.MemoryStream();
      var data = Interop.Read(bytes);
      int hard = (int)effort;
      if (format == 2) {
        // .NET's levels for Brotli are 1, 4 and 11, and the last one takes seconds for a megabyte.
        var packed = new byte[System.IO.Compression.BrotliEncoder.GetMaxCompressedLength(data.Length)];
        if (System.IO.Compression.BrotliEncoder.TryCompress(data, packed, out int length, hard == 0 ? 1 : hard == 1 ? 4 : 9, 22)) {
          return Interop.ToDafny(packed, 0, length);
        }
        using (var brotli = new System.IO.Compression.BrotliStream(target, System.IO.Compression.CompressionLevel.Optimal)) {
          brotli.Write(data, 0, data.Length);
        }
        return Interop.Own(target.ToArray());
      }
      var level = hard == 0 ? System.IO.Compression.CompressionLevel.Fastest
        : hard == 1 ? System.IO.Compression.CompressionLevel.Optimal : System.IO.Compression.CompressionLevel.SmallestSize;
      using (System.IO.Stream packer = format == 0
          ? new System.IO.Compression.GZipStream(target, level)
          : new System.IO.Compression.ZLibStream(target, level)) {
        packer.Write(data, 0, data.Length);
      }
      return Interop.Own(target.ToArray());
    }

    private static Unpacked Failed(Error error) { return Std.Wrappers.Result<DBytes, Error>.create_Failure(error); }

    private static readonly Error Cut = Plus.Compress.Error.create_NotValid(Interop.ToDafny("some of the compressed data is missing"));

    public static Unpacked Decompress(DBytes bytes, System.Numerics.BigInteger format, System.Numerics.BigInteger limit) {
      try {
        var data = Interop.Read(bytes);
        long most = limit > int.MaxValue - 100 ? int.MaxValue - 100 : (long)limit;
        var target = new System.IO.MemoryStream();
        var piece = new byte[1 << 16];
        if (format == 2) {
          using var decoder = new System.IO.Compression.BrotliDecoder();
          int at = 0;
          while (true) {
            var status = decoder.Decompress(new System.ReadOnlySpan<byte>(data, at, data.Length - at), piece, out int used, out int made);
            at += used;
            if (target.Length + made > most) { return Failed(Plus.Compress.Error.create_TooLarge(limit)); }
            target.Write(piece, 0, made);
            if (status == System.Buffers.OperationStatus.Done) {
              if (at == data.Length) { break; }
              return Failed(Plus.Compress.Error.create_NotValid(Interop.ToDafny("there are more bytes after the end")));
            }
            if (status == System.Buffers.OperationStatus.NeedMoreData) { return Failed(Cut); }
            if (status == System.Buffers.OperationStatus.InvalidData) {
              return Failed(Plus.Compress.Error.create_NotValid(Interop.ToDafny("this is not Brotli")));
            }
          }
        } else {
          // .NET takes the end of the data for the end of the content, wherever it is. With more bytes after it, which it
          // ignores when the content is complete, it finds out by itself that a checksum was cut; what was cut before
          // that is found out below.
          var source = new System.IO.MemoryStream();
          source.Write(data, 0, data.Length);
          for (int i = 0; i < 8; i++) { source.WriteByte(0xFF); }
          source.Position = 0;
          using (System.IO.Stream unpacker =
              format == 0 ? new System.IO.Compression.GZipStream(source, System.IO.Compression.CompressionMode.Decompress)
                          : new System.IO.Compression.ZLibStream(source, System.IO.Compression.CompressionMode.Decompress)) {
            int count;
            while ((count = unpacker.Read(piece, 0, piece.Length)) > 0) {
              if (target.Length + count > most) { return Failed(Plus.Compress.Error.create_TooLarge(limit)); }
              target.Write(piece, 0, count);
            }
          }
          if (!(format == 0 ? EndsAsGzip(data, target) : EndsAsZlib(data, target))) { return Failed(Cut); }
        }
        return Std.Wrappers.Result<DBytes, Error>.create_Success(Interop.Own(target.ToArray()));
      } catch (System.IO.InvalidDataException e) when (e.Message.Contains("truncated")) {
        return Failed(Cut);   // found by .NET, where the program has told it to look for this, as plus-http does
      } catch (System.Exception e) {
        return Failed(Plus.Compress.Error.create_NotValid(Interop.ToDafny(e.Message)));
      }
    }

    public static Unpacked Inflate(DBytes bytes, System.Numerics.BigInteger limit) {
      try {
        long most = limit > int.MaxValue - 100 ? int.MaxValue - 100 : (long)limit;
        var target = new System.IO.MemoryStream();
        var piece = new byte[System.Math.Clamp(most, 1, 1 << 16)];     // a dictzip file can have thousands of small pieces
        using var unpacker = new System.IO.Compression.DeflateStream(new System.IO.MemoryStream(Interop.Read(bytes), false), System.IO.Compression.CompressionMode.Decompress);
        try {
          for (int count; (count = unpacker.Read(piece, 0, piece.Length)) > 0; ) {
            if (target.Length + count > most) { return Failed(Plus.Compress.Error.create_TooLarge(limit)); }
            target.Write(piece, 0, count);
          }
        } catch (System.IO.InvalidDataException e) when (e.Message.Contains("truncated")) { }   // no end, which is fine; it says so after all that it could read
        return Std.Wrappers.Result<DBytes, Error>.create_Success(Interop.Own(target.ToArray()));
      } catch (System.Exception e) {
        return Failed(Plus.Compress.Error.create_NotValid(Interop.ToDafny(e.Message)));
      }
    }

    public static Std.Wrappers._IResult<Plus.Files.ByteReader, Plus.Files._IError> Open(Dafny.ISequence<Dafny.Rune> path, System.Numerics.BigInteger format) {
      // .NET takes a file with nothing in it for one that was packed from nothing. That is never so, and what a download leaves that failed.
      return FilesExterns.OpenThrough(path, file => file.CanSeek && file.Length == 0 ? throw new System.IO.InvalidDataException("there is nothing in it") : format == 0 ? new System.IO.Compression.GZipStream(file, System.IO.Compression.CompressionMode.Decompress)
        : format == 1 ? new System.IO.Compression.ZLibStream(file, System.IO.Compression.CompressionMode.Decompress)
        : new System.IO.Compression.BrotliStream(file, System.IO.Compression.CompressionMode.Decompress));
    }

    // The last 8 bytes are the CRC-32 and the length of the content, or of its last part: .gz files can be joined.
    private static bool EndsAsGzip(System.ReadOnlySpan<byte> data, System.IO.MemoryStream content) {
      uint sum, length;
      while (true) {
        if (data.Length < 18) { return false; }
        var end = data[^8..];
        sum = System.Buffers.Binary.BinaryPrimitives.ReadUInt32LittleEndian(end);
        length = System.Buffers.Binary.BinaryPrimitives.ReadUInt32LittleEndian(end.Slice(4));
        if (length > 0 || content.Length == 0) { break; }
        // An empty part at the end, as some programs write it. Zeros alone say nothing: what was cut can end with them too. So what is before this part has to end as it should.
        int begin = sum == 0 ? System.MemoryExtensions.LastIndexOf(data[..^17], new byte[] { 0x1f, 0x8b, 8 }) : -1;
        if (begin <= 0) { return false; }
        data = data[..begin];
      }
      if (length > content.Length) { return false; }
      uint crc = 0xFFFFFFFF;
      foreach (byte b in new System.ReadOnlySpan<byte>(content.GetBuffer(), (int)(content.Length - length), (int)length)) {
        crc = Table[(byte)(crc ^ b)] ^ (crc >> 8);
      }
      return ~crc == sum;
    }

    private static readonly uint[] Table = MakeTable();
    private static uint[] MakeTable() {
      var table = new uint[256];
      for (uint i = 0; i < 256; i++) {
        uint c = i;
        for (int k = 0; k < 8; k++) { c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1; }
        table[i] = c;
      }
      return table;
    }

    // The last 4 bytes are the Adler-32 of the content.
    private static bool EndsAsZlib(byte[] data, System.IO.MemoryStream content) {
      if (data.Length < 6) { return false; }
      uint a = 1, b = 0;
      foreach (byte x in new System.ReadOnlySpan<byte>(content.GetBuffer(), 0, (int)content.Length)) {
        a = (a + x) % 65521;
        b = (b + a) % 65521;
      }
      return System.Buffers.Binary.BinaryPrimitives.ReadUInt32BigEndian(
        new System.ReadOnlySpan<byte>(data, data.Length - 4, 4)) == (b << 16 | a);
    }
  }
}
