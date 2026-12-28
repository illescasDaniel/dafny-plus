// Externs of Plus.Files (Files.dfy). Every method catches all exceptions and maps them to
// Plus.Files.Error.
namespace Plus {
  using DString = Dafny.ISequence<Dafny.Rune>;
  using DBytes = Dafny.ISequence<byte>;
  using Error = Plus.Files._IError;

  public static class FilesExterns {
    // wantsFile: the operation needs a regular file at `path`.
    internal static Error Fail(System.Exception e, DString path, bool wantsFile) {
      string p = null;
      try { p = Interop.ToNet(path); } catch (System.Exception) { }
      bool isDirectory = false, isFile = false;
      try { isDirectory = p != null && System.IO.Directory.Exists(p); isFile = p != null && System.IO.File.Exists(p); }
      catch (System.Exception) { }

      if (e is System.Text.DecoderFallbackException) { return Plus.Files.Error.create_InvalidText(path); }
      if (e is System.ObjectDisposedException) { return Plus.Files.Error.create_Closed(path); }
      if (wantsFile && isDirectory) { return Plus.Files.Error.create_IsADirectory(path); }
      if (!wantsFile && isFile) { return Plus.Files.Error.create_NotADirectory(path); }
      if (e is System.IO.FileNotFoundException || e is System.IO.DirectoryNotFoundException) {
        return Plus.Files.Error.create_NotFound(path);
      }
      if (e is System.UnauthorizedAccessException || e is System.Security.SecurityException) {
        return Plus.Files.Error.create_PermissionDenied(path);
      }
      if (e is System.IO.PathTooLongException || e is System.ArgumentException || e is System.NotSupportedException) {
        return Plus.Files.Error.create_InvalidPath(path);
      }
      return Plus.Files.Error.create_Other(path, Interop.ToDafny(e.Message));
    }

    internal static Std.Wrappers._IResult<_System._ITuple0, Error> Pass() {
      return Std.Wrappers.Result<_System._ITuple0, Error>.create_Success(_System.Tuple0.create());
    }

    public static Std.Wrappers._IResult<DString, Error> ReadText(DString path) {
      try {
        var bytes = System.IO.File.ReadAllBytes(Interop.ToNet(path));
        int start = bytes.Length >= 3 && bytes[0] == 0xEF && bytes[1] == 0xBB && bytes[2] == 0xBF ? 3 : 0;
        var text = Interop.StrictUtf8.GetString(bytes, start, bytes.Length - start);
        return Std.Wrappers.Result<DString, Error>.create_Success(Interop.ToDafny(text));
      } catch (System.Exception e) {
        return Std.Wrappers.Result<DString, Error>.create_Failure(Fail(e, path, true));
      }
    }

    public static Std.Wrappers._IResult<DBytes, Error> ReadBytes(DString path) {
      try {
        return Std.Wrappers.Result<DBytes, Error>.create_Success(
          Interop.ToDafny(System.IO.File.ReadAllBytes(Interop.ToNet(path))));
      } catch (System.Exception e) {
        return Std.Wrappers.Result<DBytes, Error>.create_Failure(Fail(e, path, true));
      }
    }

    public static Std.Wrappers._IResult<_System._ITuple0, Error> WriteText(DString path, DString text) {
      try {
        System.IO.File.WriteAllBytes(Interop.ToNet(path), Interop.LenientUtf8.GetBytes(Interop.ToNet(text)));
        return Pass();
      } catch (System.Exception e) {
        return Std.Wrappers.Result<_System._ITuple0, Error>.create_Failure(Fail(e, path, true));
      }
    }

    public static Std.Wrappers._IResult<_System._ITuple0, Error> WriteBytes(DString path, DBytes bytes) {
      try {
        System.IO.File.WriteAllBytes(Interop.ToNet(path), bytes.CloneAsArray());
        return Pass();
      } catch (System.Exception e) {
        return Std.Wrappers.Result<_System._ITuple0, Error>.create_Failure(Fail(e, path, true));
      }
    }

    public static Std.Wrappers._IResult<_System._ITuple0, Error> Append(DString path, DString text) {
      try {
        var bytes = Interop.LenientUtf8.GetBytes(Interop.ToNet(text));
        using (var stream = new System.IO.FileStream(Interop.ToNet(path), System.IO.FileMode.Append,
                                                     System.IO.FileAccess.Write)) {
          stream.Write(bytes, 0, bytes.Length);
        }
        return Pass();
      } catch (System.Exception e) {
        return Std.Wrappers.Result<_System._ITuple0, Error>.create_Failure(Fail(e, path, true));
      }
    }

    public static bool Exists(DString path) {
      try {
        var p = Interop.ToNet(path);
        return System.IO.File.Exists(p) || System.IO.Directory.Exists(p);
      } catch (System.Exception) {
        return false;
      }
    }

    public static bool IsDirectory(DString path) {
      try {
        return System.IO.Directory.Exists(Interop.ToNet(path));
      } catch (System.Exception) {
        return false;
      }
    }

    public static Std.Wrappers._IResult<_System._ITuple0, Error> Delete(DString path) {
      bool isDirectory = false;
      try {
        var p = Interop.ToNet(path);
        isDirectory = System.IO.Directory.Exists(p);
        bool isLink = new System.IO.FileInfo(p).LinkTarget != null;
        if (isDirectory) {
          if (!isLink && System.IO.Directory.GetFileSystemEntries(p).Length > 0) {
            return Std.Wrappers.Result<_System._ITuple0, Error>.create_Failure(Plus.Files.Error.create_DirectoryNotEmpty(path));
          }
          System.IO.Directory.Delete(p, false);
        } else if (isLink || System.IO.File.Exists(p)) {
          System.IO.File.Delete(p);
        } else {
          return Std.Wrappers.Result<_System._ITuple0, Error>.create_Failure(Plus.Files.Error.create_NotFound(path));
        }
        return Pass();
      } catch (System.Exception e) {
        return Std.Wrappers.Result<_System._ITuple0, Error>.create_Failure(Fail(e, path, !isDirectory));
      }
    }

    public static Std.Wrappers._IResult<Dafny.ISequence<DString>, Error> List(DString path) {
      try {
        var entries = System.IO.Directory.GetFileSystemEntries(Interop.ToNet(path));
        var names = new DString[entries.Length];
        for (int i = 0; i < entries.Length; i++) {
          names[i] = Interop.ToDafny(System.IO.Path.GetFileName(entries[i]));
        }
        System.Array.Sort(names, CompareCodePoints);
        return Std.Wrappers.Result<Dafny.ISequence<DString>, Error>.create_Success(
          Dafny.Sequence<DString>.FromArray(names));
      } catch (System.Exception e) {
        return Std.Wrappers.Result<Dafny.ISequence<DString>, Error>.create_Failure(Fail(e, path, false));
      }
    }

    private static int CompareCodePoints(DString a, DString b) {
      long n = System.Math.Min(a.LongCount, b.LongCount);
      for (long i = 0; i < n; i++) {
        int c = a.Select(i).Value.CompareTo(b.Select(i).Value);
        if (c != 0) { return c; }
      }
      return a.LongCount.CompareTo(b.LongCount);
    }

    public static Std.Wrappers._IResult<_System._ITuple0, Error> CreateDirectory(DString path) {
      try {
        System.IO.Directory.CreateDirectory(Interop.ToNet(path));
        return Pass();
      } catch (System.Exception e) {
        return Std.Wrappers.Result<_System._ITuple0, Error>.create_Failure(Fail(e, path, false));
      }
    }
  
    public static Std.Wrappers._IResult<Plus.Files.Reader, Error> OpenRead(DString path) {
      try {
        var stream = new System.IO.FileStream(Interop.ToNet(path), System.IO.FileMode.Open,
                                              System.IO.FileAccess.Read, System.IO.FileShare.Read);
        var reader = new Plus.Files.Reader();
        reader.path = path;
        reader.reader = new System.IO.StreamReader(stream, Interop.StrictUtf8, true, 1 << 16);
        return Std.Wrappers.Result<Plus.Files.Reader, Error>.create_Success(reader);
      } catch (System.Exception e) {
        return Std.Wrappers.Result<Plus.Files.Reader, Error>.create_Failure(Fail(e, path, true));
      }
    }

    public static Std.Wrappers._IResult<Plus.Files.ByteReader, Error> OpenBytes(DString path) {
      try {
        var stream = new System.IO.FileStream(Interop.ToNet(path), System.IO.FileMode.Open,
                                              System.IO.FileAccess.Read, System.IO.FileShare.Read);
        return Std.Wrappers.Result<Plus.Files.ByteReader, Error>.create_Success(
          new Plus.Files.ByteReader { path = path, stream = stream });
      } catch (System.Exception e) {
        return Std.Wrappers.Result<Plus.Files.ByteReader, Error>.create_Failure(Fail(e, path, true));
      }
    }

    private static Std.Wrappers._IResult<Plus.Files.Writer, Error> Open(DString path, System.IO.FileMode mode) {
      try {
        var stream = new System.IO.FileStream(Interop.ToNet(path), mode, System.IO.FileAccess.Write);
        var writer = new Plus.Files.Writer();
        writer.path = path;
        writer.writer = new System.IO.StreamWriter(stream, Interop.LenientUtf8, 1 << 16);
        return Std.Wrappers.Result<Plus.Files.Writer, Error>.create_Success(writer);
      } catch (System.Exception e) {
        return Std.Wrappers.Result<Plus.Files.Writer, Error>.create_Failure(Fail(e, path, true));
      }
    }

    public static Std.Wrappers._IResult<Plus.Files.Writer, Error> OpenWrite(DString path) {
      return Open(path, System.IO.FileMode.Create);
    }

    public static Std.Wrappers._IResult<Plus.Files.Writer, Error> OpenAppend(DString path) {
      return Open(path, System.IO.FileMode.Append);
    }
  }
}

// The other half of the classes Dafny generates for `Reader` and `Writer` in module Plus.Files.
namespace Plus.Files {
  using DString = Dafny.ISequence<Dafny.Rune>;

  public partial class Reader {
    internal DString path;
    internal System.IO.StreamReader reader;

    // Synchronized: handlers that run in parallel can share a file.
    [System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.Synchronized)]
    public Std.Wrappers._IResult<Std.Wrappers._IOption<DString>, _IError> ReadLine() {
      try {
        // StreamReader.ReadLine would also end lines at a lone "\r"; ours end at "\n" only.
        var line = new System.Text.StringBuilder();
        int c = reader.Read();
        if (c < 0) {
          return Std.Wrappers.Result<Std.Wrappers._IOption<DString>, _IError>.create_Success(
            Std.Wrappers.Option<DString>.create_None());
        }
        while (c >= 0 && c != '\n') {
          line.Append((char)c);
          c = reader.Read();
        }
        if (line.Length > 0 && line[line.Length - 1] == '\r') { line.Length--; }
        return Std.Wrappers.Result<Std.Wrappers._IOption<DString>, _IError>.create_Success(
          Std.Wrappers.Option<DString>.create_Some(Plus.Interop.ToDafny(line.ToString())));
      } catch (System.Exception e) {
        return Std.Wrappers.Result<Std.Wrappers._IOption<DString>, _IError>.create_Failure(
          Plus.FilesExterns.Fail(e, path, true));
      }
    }

    [System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.Synchronized)]
    public Std.Wrappers._IResult<_System._ITuple0, _IError> Close() {
      try {
        reader.Dispose();
        return Plus.FilesExterns.Pass();
      } catch (System.Exception e) {
        return Std.Wrappers.Result<_System._ITuple0, _IError>.create_Failure(Plus.FilesExterns.Fail(e, path, true));
      }
    }
  }

  public partial class ByteReader {
    private const int Most = 1 << 20;   // in one call, whatever is asked for
    internal DString path;
    internal System.IO.FileStream stream;

    [System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.Synchronized)]
    public System.Numerics.BigInteger Length() {
      try { return stream.CanSeek ? stream.Length : 0; } catch (System.Exception) { return 0; }
    }

    [System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.Synchronized)]
    public Std.Wrappers._IResult<Dafny.ISequence<byte>, _IError> Read(System.Numerics.BigInteger most) {
      try {
        var bytes = new byte[most > Most ? Most : System.Math.Max(1, (int)most)];
        int count = stream.Read(bytes, 0, bytes.Length);
        return Std.Wrappers.Result<Dafny.ISequence<byte>, _IError>.create_Success(
          count == bytes.Length ? Plus.Interop.ToDafny(bytes) : Plus.Interop.ToDafny(bytes, 0, count));
      } catch (System.Exception e) {
        return Std.Wrappers.Result<Dafny.ISequence<byte>, _IError>.create_Failure(Plus.FilesExterns.Fail(e, path, true));
      }
    }

    [System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.Synchronized)]
    public Std.Wrappers._IResult<_System._ITuple0, _IError> Close() {
      try {
        stream.Dispose();
        return Plus.FilesExterns.Pass();
      } catch (System.Exception e) {
        return Std.Wrappers.Result<_System._ITuple0, _IError>.create_Failure(Plus.FilesExterns.Fail(e, path, true));
      }
    }
  }

  public partial class Writer {
    internal DString path;
    internal System.IO.StreamWriter writer;

    [System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.Synchronized)]
    public Std.Wrappers._IResult<_System._ITuple0, _IError> Write(DString text) {
      try {
        writer.Write(Plus.Interop.ToNet(text));
        return Plus.FilesExterns.Pass();
      } catch (System.Exception e) {
        return Std.Wrappers.Result<_System._ITuple0, _IError>.create_Failure(Plus.FilesExterns.Fail(e, path, true));
      }
    }

    [System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.Synchronized)]
    public Std.Wrappers._IResult<_System._ITuple0, _IError> WriteBytes(Dafny.ISequence<byte> bytes) {
      try {
        writer.Flush();   // the text before it goes first
        writer.BaseStream.Write(bytes.CloneAsArray());
        return Plus.FilesExterns.Pass();
      } catch (System.Exception e) {
        return Std.Wrappers.Result<_System._ITuple0, _IError>.create_Failure(Plus.FilesExterns.Fail(e, path, true));
      }
    }

    [System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.Synchronized)]
    public Std.Wrappers._IResult<_System._ITuple0, _IError> Flush() {
      try {
        writer.Flush();
        return Plus.FilesExterns.Pass();
      } catch (System.Exception e) {
        return Std.Wrappers.Result<_System._ITuple0, _IError>.create_Failure(Plus.FilesExterns.Fail(e, path, true));
      }
    }

    [System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.Synchronized)]
    public Std.Wrappers._IResult<_System._ITuple0, _IError> Close() {
      try {
        writer.Dispose();
        return Plus.FilesExterns.Pass();
      } catch (System.Exception e) {
        return Std.Wrappers.Result<_System._ITuple0, _IError>.create_Failure(Plus.FilesExterns.Fail(e, path, true));
      }
    }
  }
}
