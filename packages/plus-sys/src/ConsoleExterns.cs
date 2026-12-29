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

    // ---- output: also for `print`, from the start of the program. A `print` cannot say that it failed, see End.
    private static readonly Utf8Writer output = new Utf8Writer(SystemInterop.Output.Open(1)) { AutoFlush = true, whenLost = e => lost ??= e };
    private static readonly System.IO.Stream errors = SystemInterop.Output.Open(2);
    private static System.IO.TextWriter shared;   // `output` behind the lock that `print` takes
    private static bool isUsed;
    private static readonly object writing = new object();

    [System.Runtime.CompilerServices.ModuleInitializer]
    internal static void Install() {
      System.Console.SetOut(output);
      shared = System.Console.Out;
      System.AppDomain.CurrentDomain.ProcessExit += (sender, args) => End();
    }

    private static Utf8Writer Output() {
      if (!isUsed) {
        isUsed = true;
        // Like C: write through on a terminal, buffer when redirected. A program that has only `print` does without: when it crashes, its
        // last words are there.
        output.AutoFlush = !System.Console.IsOutputRedirected;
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

    private static System.Exception lost;   // why some output did not arrive

    // Callers are told, but `var _ := Console.Flush();` is easily written.
    private static Error Lose(System.Exception e) {
      lost ??= e;
      return Fail(e);
    }

    // Before something else: whoever asked for that does not hear whether this worked, but see End.
    internal static void FlushOutput() {
      try { lock (writing) { shared.Flush(); } } catch (System.Exception e) { lost ??= e; }
    }

    // A program whose output is not all there must not end as if it were: it says so, and its exit code is 1 instead of 0.
    // Unless whoever reads has left, as `head` does: that one has what it wanted.
    private static void End() {
      FlushOutput();
      var why = System.Threading.Interlocked.Exchange(ref lost, null);
      if (why == null || why is System.ObjectDisposedException || why.HResult == SystemInterop.BrokenPipe) { return; }
      try { System.Console.Error.WriteLine("standard output: " + why.Message); } catch (System.Exception) { }
      if (System.Environment.ExitCode == 0) { System.Environment.ExitCode = 1; }
    }

    private static Utf8Reader Input() {
      // FlushOutput: to show a prompt before waiting for the answer.
      return input ??= new Utf8Reader(System.Console.OpenStandardInput(), false, FlushOutput);
    }

    private static Error Fail(System.Exception e) {
      // .NET says for a closed standard input that access is denied.
      if (e is System.ObjectDisposedException || e is System.UnauthorizedAccessException || e.HResult == SystemInterop.BadDescriptor) {
        return Plus.Console.Error.create_Closed();
      }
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
        return Std.Wrappers.Result<_System._ITuple0, Error>.create_Failure(Lose(e));
      }
    }

    public static Std.Wrappers._IResult<_System._ITuple0, Error> WriteLine(DString text) {
      try {
        Put(text, true);
        return Std.Wrappers.Result<_System._ITuple0, Error>.create_Success(_System.Tuple0.create());
      } catch (System.Exception e) {
        return Std.Wrappers.Result<_System._ITuple0, Error>.create_Failure(Lose(e));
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
        return Std.Wrappers.Result<_System._ITuple0, Error>.create_Failure(Lose(e));
      }
    }

    public static Std.Wrappers._IResult<_System._ITuple0, Error> WriteError(DString text) {
      try {
        FlushOutput();
        var bytes = Utf8Writer.Bytes(text);
        lock (errors) { errors.Write(bytes); }   // a long line can take several steps, and other threads write here as well
        return Std.Wrappers.Result<_System._ITuple0, Error>.create_Success(_System.Tuple0.create());
      } catch (System.Exception e) {
        return Std.Wrappers.Result<_System._ITuple0, Error>.create_Failure(Fail(e));
      }
    }

    public static Std.Wrappers._IResult<_System._ITuple0, Error> Flush() {
      try {
        lock (writing) { shared.Flush(); }
        return Std.Wrappers.Result<_System._ITuple0, Error>.create_Success(_System.Tuple0.create());
      } catch (System.Exception e) {
        return Std.Wrappers.Result<_System._ITuple0, Error>.create_Failure(Lose(e));
      }
    }
  }
}
