// Externs of Plus.Archive (Archive.dfy): a .zip that is written piece by piece, with ZipArchive of .NET, which does zip64 when it is needed.
namespace Plus {
  using DString = Dafny.ISequence<Dafny.Rune>;
  using Error = Plus.Files._IError;
  using Made = Std.Wrappers._IResult<Plus.Archive.ZipWriter, Plus.Files._IError>;

  public static class ArchiveExterns {
    public static Made CreateZip(DString path) {
      bool isNew = false;
      System.IO.FileStream file = null;
      try {
        string p = FilesExterns.PathOf(path);
        file = new System.IO.FileStream(p, System.IO.FileMode.CreateNew, System.IO.FileAccess.Write, System.IO.FileShare.None, 1 << 16);
        isNew = true;
        var zip = new Plus.Archive.ZipWriter { path = path, place = System.IO.Path.GetFullPath(p), file = file };
        zip.archive = new System.IO.Compression.ZipArchive(file, System.IO.Compression.ZipArchiveMode.Create);
        return Std.Wrappers.Result<Plus.Archive.ZipWriter, Error>.create_Success(zip);
      } catch (System.IO.IOException e) when (!isNew && !FilesExterns.IsFull(e) && FilesExterns.IsThere(path)) {
        return Std.Wrappers.Result<Plus.Archive.ZipWriter, Error>.create_Failure(Plus.Files.Error.create_AlreadyExists(path));
      } catch (System.Exception e) {
        file?.Dispose();
        return Std.Wrappers.Result<Plus.Archive.ZipWriter, Error>.create_Failure(FilesExterns.Fail(e, path, true));
      }
    }
  }
}

namespace Plus.Archive {
  using DString = Dafny.ISequence<Dafny.Rune>;
  using Error = Plus.Files._IError;

  public partial class ZipWriter {
    internal DString path;
    internal string place;   // of the file, whatever the working directory is later
    internal System.IO.FileStream file;
    internal System.IO.Compression.ZipArchive archive;
    private Plus.Files.Writer entry;   // the last one that was begun
    internal volatile System.Exception broken;   // an entry is not whole: the zip cannot be finished
    private Std.Wrappers._IResult<_System._ITuple0, Error> end;   // not null: finished or given up

    [System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.Synchronized)]
    public Std.Wrappers._IResult<Plus.Files.Writer, Error> Begin(DString name, bool hasTime, System.Numerics.BigInteger milliseconds, bool compressed) {
      try {
        if (end != null) { return Std.Wrappers.Result<Plus.Files.Writer, Error>.create_Failure(Plus.Files.Error.create_Closed(path)); }
        EndEntry();
        if (broken == null) {
          var made = archive.CreateEntry(Plus.Interop.ToNet(name),
            compressed ? System.IO.Compression.CompressionLevel.Optimal : System.IO.Compression.CompressionLevel.NoCompression);
          if (hasTime) { made.LastWriteTime = TimeOf(milliseconds); }
          entry = Plus.FilesExterns.Writing(path, new EntryStream(this, made.Open()));
          return Std.Wrappers.Result<Plus.Files.Writer, Error>.create_Success(entry);
        }
      } catch (System.Exception e) {
        broken ??= e;
      }
      return Std.Wrappers.Result<Plus.Files.Writer, Error>.create_Failure(Plus.FilesExterns.Fail(broken, path, true));
    }

    // The format has the time of the clock here, from 1980 to 2107.
    private static System.DateTimeOffset TimeOf(System.Numerics.BigInteger milliseconds) {
      const long First = 315_446_400_000, Last = 4_354_732_800_000;   // some days beyond both ends, for every time zone
      var time = System.DateTimeOffset.FromUnixTimeMilliseconds((long)System.Numerics.BigInteger.Max(First, System.Numerics.BigInteger.Min(Last, milliseconds))).ToLocalTime();
      if (time.Year < 1980) { return new System.DateTimeOffset(1980, 1, 1, 0, 0, 0, time.Offset); }
      return time.Year > 2107 ? new System.DateTimeOffset(2107, 12, 31, 23, 59, 58, time.Offset) : time;
    }

    private void EndEntry() {
      if (entry == null) { return; }
      var closed = entry.Close();   // what is still in its buffer
      entry = null;
      if (closed.is_Failure) { broken ??= new System.IO.IOException("an entry could not be written to its end"); }
    }

    [System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.Synchronized)]
    public Std.Wrappers._IResult<_System._ITuple0, Error> Close() {
      if (end != null) { return end; }
      try {
        EndEntry();
        if (broken == null) {
          archive.Dispose();   // writes the list of the entries, and closes the file
          return end = Plus.FilesExterns.Pass();
        }
      } catch (System.Exception e) {
        broken ??= e;
      }
      Delete();
      return end = Std.Wrappers.Result<_System._ITuple0, Error>.create_Failure(Plus.FilesExterns.Fail(broken, path, true));
    }

    [System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.Synchronized)]
    public void Discard() {
      if (end != null) { return; }
      try { EndEntry(); } catch (System.Exception) { }
      Delete();
      end = Std.Wrappers.Result<_System._ITuple0, Error>.create_Failure(Plus.Files.Error.create_Closed(path));
    }

    // The archive is not disposed: it would write the rest of a file that goes away.
    private void Delete() {
      try { file.Dispose(); } catch (System.Exception) { }
      try { System.IO.File.Delete(place); } catch (System.Exception) { }
    }

    // One entry. What fails here is remembered: also when the program goes on, the zip is not finished then.
    private sealed class EntryStream : System.IO.Stream {
      private readonly ZipWriter zip;
      private readonly System.IO.Stream inner;
      private bool isClosed;

      public EntryStream(ZipWriter zip, System.IO.Stream inner) { this.zip = zip; this.inner = inner; }

      public override void Write(System.ReadOnlySpan<byte> bytes) {
        try { inner.Write(bytes); } catch (System.Exception e) { zip.broken ??= e; throw; }
      }
      public override void Write(byte[] bytes, int start, int count) { Write(new System.ReadOnlySpan<byte>(bytes, start, count)); }
      // Nothing: a flush of the packer would end a block at each piece, and the zip would be larger.
      public override void Flush() { }

      protected override void Dispose(bool isDisposing) {
        if (!isDisposing || isClosed) { return; }
        isClosed = true;
        try { inner.Dispose(); } catch (System.Exception e) { zip.broken ??= e; throw; }
      }

      public override bool CanRead => false;
      public override bool CanSeek => false;
      public override bool CanWrite => true;
      public override long Length => throw new System.NotSupportedException();
      public override long Position { get => throw new System.NotSupportedException(); set => throw new System.NotSupportedException(); }
      public override int Read(byte[] bytes, int start, int count) { throw new System.NotSupportedException(); }
      public override long Seek(long offset, System.IO.SeekOrigin origin) { throw new System.NotSupportedException(); }
      public override void SetLength(long length) { throw new System.NotSupportedException(); }
    }
  }
}
