// Externs of Plus.Console (Console.dfy). Every method catches all exceptions.
namespace Plus {
  using DString = Dafny.ISequence<Dafny.Rune>;
  using DBytes = Dafny.ISequence<byte>;
  using Error = Plus.Console._IError;

  // Threads: the Read* methods are synchronized with each other, and everything that writes holds
  // `writing`. A blocked read does not stop another thread from writing.
  public static class ConsoleExterns {
    // ---- input: one buffer over the raw stream, shared by all Read* methods
    private static System.IO.Stream input;
    private static readonly byte[] buffer = new byte[1 << 16];
    private static int position, length;

    // ---- output: installed on first use, see Output()
    private static System.IO.Stream outputStream;
    private static System.IO.TextWriter output;
    private static readonly object writing = new object();

    private static System.IO.TextWriter Output() {
      if (output == null) {
        outputStream = System.Console.OpenStandardOutput();
        var writer = new System.IO.StreamWriter(outputStream, Interop.LenientUtf8, 1 << 16);
        // Like C: write through on a terminal, buffer when redirected.
        writer.AutoFlush = !System.Console.IsOutputRedirected;
        System.Console.SetOut(writer);   // `print` now shares the buffer
        output = System.Console.Out;
        System.AppDomain.CurrentDomain.ProcessExit += (sender, args) => FlushOutput();
      }
      return output;
    }

    internal static void FlushOutput() {
      try { lock (writing) { if (output != null) { output.Flush(); } } } catch (System.Exception) { }
    }

    // Refills the buffer; false at end of input.
    private static bool Fill() {
      if (input == null) { input = System.Console.OpenStandardInput(); }
      FlushOutput();   // show a prompt before waiting for the answer
      position = 0;
      length = input.Read(buffer, 0, buffer.Length);
      return length > 0;
    }

    private static Error Fail(System.Exception e) {
      if (e is System.ObjectDisposedException) { return Plus.Console.Error.create_Closed(); }
      return Plus.Console.Error.create_IoError(Interop.ToDafny(e.Message));
    }

    [System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.Synchronized)]
    public static Std.Wrappers._IResult<Std.Wrappers._IOption<DString>, Error> ReadLine() {
      try {
        System.IO.MemoryStream longLine = null;   // only for lines that span buffer refills
        string line = null;
        while (line == null) {
          if (position == length && !Fill()) {
            if (longLine == null) {
              return Std.Wrappers.Result<Std.Wrappers._IOption<DString>, Error>.create_Success(
                Std.Wrappers.Option<DString>.create_None());
            }
            line = Interop.LenientUtf8.GetString(longLine.GetBuffer(), 0, (int)longLine.Length);
            break;
          }
          int newline = System.Array.IndexOf(buffer, (byte)'\n', position, length - position);
          int end = newline >= 0 ? newline : length;
          if (newline >= 0 && longLine == null) {
            line = Interop.LenientUtf8.GetString(buffer, position, end - position);
          } else {
            longLine ??= new System.IO.MemoryStream();
            longLine.Write(buffer, position, end - position);
            if (newline >= 0) {
              line = Interop.LenientUtf8.GetString(longLine.GetBuffer(), 0, (int)longLine.Length);
            }
          }
          position = newline >= 0 ? newline + 1 : length;
        }
        if (line.EndsWith('\r')) { line = line.Substring(0, line.Length - 1); }
        return Std.Wrappers.Result<Std.Wrappers._IOption<DString>, Error>.create_Success(
          Std.Wrappers.Option<DString>.create_Some(Interop.ToDafny(line)));
      } catch (System.Exception e) {
        return Std.Wrappers.Result<Std.Wrappers._IOption<DString>, Error>.create_Failure(Fail(e));
      }
    }

    private static byte[] RemainingBytes() {
      var all = new System.IO.MemoryStream();
      do {
        all.Write(buffer, position, length - position);
        position = length;
      } while (Fill());
      return all.ToArray();
    }

    [System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.Synchronized)]
    public static Std.Wrappers._IResult<DString, Error> ReadAll() {
      try {
        var bytes = RemainingBytes();
        return Std.Wrappers.Result<DString, Error>.create_Success(
          Interop.ToDafny(Interop.LenientUtf8.GetString(bytes)));
      } catch (System.Exception e) {
        return Std.Wrappers.Result<DString, Error>.create_Failure(Fail(e));
      }
    }

    [System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.Synchronized)]
    public static Std.Wrappers._IResult<DBytes, Error> ReadAllBytes() {
      try {
        return Std.Wrappers.Result<DBytes, Error>.create_Success(Interop.ToDafny(RemainingBytes()));
      } catch (System.Exception e) {
        return Std.Wrappers.Result<DBytes, Error>.create_Failure(Fail(e));
      }
    }

    [System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.Synchronized)]
    public static Std.Wrappers._IResult<DBytes, Error> ReadBytes(System.Numerics.BigInteger maxCount) {
      try {
        int count = 0;
        if (!maxCount.IsZero && (position < length || Fill())) {
          int available = length - position;
          count = maxCount < available ? (int)maxCount : available;
        }
        var bytes = Interop.ToDafny(buffer, position, count);
        position += count;
        return Std.Wrappers.Result<DBytes, Error>.create_Success(bytes);
      } catch (System.Exception e) {
        return Std.Wrappers.Result<DBytes, Error>.create_Failure(Fail(e));
      }
    }

    public static Std.Wrappers._IResult<_System._ITuple0, Error> Write(DString text) {
      try {
        lock (writing) { Interop.WriteTo(Output(), text); }
        return Std.Wrappers.Result<_System._ITuple0, Error>.create_Success(_System.Tuple0.create());
      } catch (System.Exception e) {
        return Std.Wrappers.Result<_System._ITuple0, Error>.create_Failure(Fail(e));
      }
    }

    public static Std.Wrappers._IResult<_System._ITuple0, Error> WriteLine(DString text) {
      try {
        lock (writing) { Interop.WriteTo(Output(), text, true); }
        return Std.Wrappers.Result<_System._ITuple0, Error>.create_Success(_System.Tuple0.create());
      } catch (System.Exception e) {
        return Std.Wrappers.Result<_System._ITuple0, Error>.create_Failure(Fail(e));
      }
    }

    public static Std.Wrappers._IResult<_System._ITuple0, Error> WriteBytes(DBytes bytes) {
      try {
        var array = bytes.CloneAsArray();
        lock (writing) {
          Output().Flush();   // keep the order with text written before
          outputStream.Write(array, 0, array.Length);
          outputStream.Flush();
        }
        return Std.Wrappers.Result<_System._ITuple0, Error>.create_Success(_System.Tuple0.create());
      } catch (System.Exception e) {
        return Std.Wrappers.Result<_System._ITuple0, Error>.create_Failure(Fail(e));
      }
    }

    public static Std.Wrappers._IResult<_System._ITuple0, Error> WriteError(DString text) {
      try {
        FlushOutput();
        System.Console.Error.Write(Interop.ToNet(text));
        return Std.Wrappers.Result<_System._ITuple0, Error>.create_Success(_System.Tuple0.create());
      } catch (System.Exception e) {
        return Std.Wrappers.Result<_System._ITuple0, Error>.create_Failure(Fail(e));
      }
    }

    public static Std.Wrappers._IResult<_System._ITuple0, Error> Flush() {
      try {
        lock (writing) { if (output != null) { output.Flush(); } }
        System.Console.Error.Flush();
        return Std.Wrappers.Result<_System._ITuple0, Error>.create_Success(_System.Tuple0.create());
      } catch (System.Exception e) {
        return Std.Wrappers.Result<_System._ITuple0, Error>.create_Failure(Fail(e));
      }
    }
  }
}
