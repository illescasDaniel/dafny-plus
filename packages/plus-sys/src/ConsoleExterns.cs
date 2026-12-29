// Externs of Plus.Console (Console.dfy). Every method catches all exceptions.
namespace Plus {
  using DString = Dafny.ISequence<Dafny.Rune>;
  using DBytes = Dafny.ISequence<byte>;
  using Error = Plus.Console._IError;

  // Threads: the Read* methods are synchronized with each other, and everything that writes holds
  // `writing`. A blocked read does not stop another thread from writing.
  public static class ConsoleExterns {
    // ---- input: one buffer over the raw stream, shared by all Read* methods
    private static Utf8Reader input;

    // ---- output: installed on first use, see Output()
    private static Utf8Writer output;
    private static System.IO.TextWriter shared;   // `output` behind the lock that `print` takes
    private static readonly object writing = new object();

    private static Utf8Writer Output() {
      if (output == null) {
        var writer = new Utf8Writer(System.Console.OpenStandardOutput());
        // Like C: write through on a terminal, buffer when redirected.
        writer.AutoFlush = !System.Console.IsOutputRedirected;
        System.Console.SetOut(writer);   // `print` now shares the buffer
        shared = System.Console.Out;
        output = writer;
        System.AppDomain.CurrentDomain.ProcessExit += (sender, args) => FlushOutput();
      }
      return output;
    }

    // The writer of Console.Out locks itself for each `print`; so do we.
    private static void Put(DString text, bool isLine) {
      lock (writing) {
        var writer = Output();
        lock (shared) { writer.WriteText(text, isLine); }
      }
    }

    internal static void FlushOutput() {
      try { lock (writing) { if (output != null) { shared.Flush(); } } } catch (System.Exception) { }
    }

    private static Utf8Reader Input() {
      // FlushOutput: to show a prompt before waiting for the answer.
      return input ??= new Utf8Reader(System.Console.OpenStandardInput(), false, FlushOutput);
    }

    private static Error Fail(System.Exception e) {
      if (e is System.ObjectDisposedException) { return Plus.Console.Error.create_Closed(); }
      return Plus.Console.Error.create_IoError(Interop.ToDafny(e.Message));
    }

    [System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.Synchronized)]
    public static Std.Wrappers._IResult<Std.Wrappers._IOption<DString>, Error> ReadLine() {
      try {
        var line = Input().ReadLine();
        return Std.Wrappers.Result<Std.Wrappers._IOption<DString>, Error>.create_Success(
          line == null ? Std.Wrappers.Option<DString>.create_None() : Std.Wrappers.Option<DString>.create_Some(line));
      } catch (System.Exception e) {
        return Std.Wrappers.Result<Std.Wrappers._IOption<DString>, Error>.create_Failure(Fail(e));
      }
    }

    [System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.Synchronized)]
    public static Std.Wrappers._IResult<DString, Error> ReadAll() {
      try {
        return Std.Wrappers.Result<DString, Error>.create_Success(Interop.ToText(Input().ReadRest()));
      } catch (System.Exception e) {
        return Std.Wrappers.Result<DString, Error>.create_Failure(Fail(e));
      }
    }

    [System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.Synchronized)]
    public static Std.Wrappers._IResult<DBytes, Error> ReadAllBytes() {
      try {
        return Std.Wrappers.Result<DBytes, Error>.create_Success(Interop.Own(Input().ReadRest()));
      } catch (System.Exception e) {
        return Std.Wrappers.Result<DBytes, Error>.create_Failure(Fail(e));
      }
    }

    [System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.Synchronized)]
    public static Std.Wrappers._IResult<DBytes, Error> ReadBytes(System.Numerics.BigInteger maxCount) {
      try {
        int most = maxCount > int.MaxValue ? int.MaxValue : (int)maxCount;
        return Std.Wrappers.Result<DBytes, Error>.create_Success(Interop.Own(Input().ReadSome(most)));
      } catch (System.Exception e) {
        return Std.Wrappers.Result<DBytes, Error>.create_Failure(Fail(e));
      }
    }

    public static Std.Wrappers._IResult<_System._ITuple0, Error> Write(DString text) {
      try {
        Put(text, false);
        return Std.Wrappers.Result<_System._ITuple0, Error>.create_Success(_System.Tuple0.create());
      } catch (System.Exception e) {
        return Std.Wrappers.Result<_System._ITuple0, Error>.create_Failure(Fail(e));
      }
    }

    public static Std.Wrappers._IResult<_System._ITuple0, Error> WriteLine(DString text) {
      try {
        Put(text, true);
        return Std.Wrappers.Result<_System._ITuple0, Error>.create_Success(_System.Tuple0.create());
      } catch (System.Exception e) {
        return Std.Wrappers.Result<_System._ITuple0, Error>.create_Failure(Fail(e));
      }
    }

    public static Std.Wrappers._IResult<_System._ITuple0, Error> WriteBytes(DBytes bytes) {
      try {
        var array = Interop.Read(bytes);
        lock (writing) {
          var writer = Output();
          lock (shared) {
            writer.WriteBytes(array);
            writer.Flush();
          }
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
        lock (writing) { if (output != null) { shared.Flush(); } }
        System.Console.Error.Flush();
        return Std.Wrappers.Result<_System._ITuple0, Error>.create_Success(_System.Tuple0.create());
      } catch (System.Exception e) {
        return Std.Wrappers.Result<_System._ITuple0, Error>.create_Failure(Fail(e));
      }
    }
  }
}
