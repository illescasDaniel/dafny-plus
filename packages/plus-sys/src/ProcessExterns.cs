// Externs of Plus.Process (Process.dfy). Every method catches all exceptions.
namespace Plus {
  using DString = Dafny.ISequence<Dafny.Rune>;
  using Error = Plus.Process._IError;
  using Output = Plus.Process._IOutput;

  public static class ProcessExterns {
    private static Std.Wrappers._IResult<Output, Error> Refuse(Error error) {
      return Std.Wrappers.Result<Output, Error>.create_Failure(error);
    }

    // .NET would also look next to this executable and in the working directory; PATH alone is what a
    // shell does. Null when there is no such program. `denied`: one was found that may not be executed.
    public static string FindProgram(string command, string path, out bool denied) {
      denied = false;
      if (System.OperatingSystem.IsWindows()) { return command; }
      var candidates = new System.Collections.Generic.List<string>();
      if (command.Contains('/')) {
        try { candidates.Add(System.IO.Path.GetFullPath(SystemInterop.Resolved(command))); } catch (System.IO.DirectoryNotFoundException) { }
      } else {
        foreach (var directory in (path ?? "").Split(':')) {
          if (directory.StartsWith('/')) { candidates.Add(System.IO.Path.Combine(directory, command)); }
        }
      }
      const System.IO.UnixFileMode anyExecute = System.IO.UnixFileMode.UserExecute
        | System.IO.UnixFileMode.GroupExecute | System.IO.UnixFileMode.OtherExecute;
      foreach (var candidate in candidates) {
        if (System.IO.Directory.Exists(candidate)) { denied = command.Contains('/'); continue; }
        if (!System.IO.File.Exists(candidate)) { continue; }
        if (!System.OperatingSystem.IsWindows() && (System.IO.File.GetUnixFileMode(candidate) & anyExecute) != 0) {
          denied = false;
          return candidate;
        }
        denied = true;
      }
      return null;
    }

    // Own threads: the thread pool may be busy with the callers of Run.
    private static System.Threading.Tasks.Task<T> Start<T>(System.Func<T> work) {
      return System.Threading.Tasks.Task.Factory.StartNew(work, System.Threading.CancellationToken.None,
        System.Threading.Tasks.TaskCreationOptions.LongRunning, System.Threading.Tasks.TaskScheduler.Default);
    }

    // Everything a program writes to one of its outputs, until nobody holds that output or `stop` says so.
    private sealed class Reader {
      private readonly Attempt attempt;
      private readonly System.IO.MemoryStream all = new System.IO.MemoryStream();
      private long count;
      public readonly System.Threading.Tasks.Task Done;

      public Reader(Attempt attempt, System.IO.Stream stream, System.Threading.CancellationToken stop) {
        this.attempt = attempt;
        Done = Start(() => { Read(stream, stop); return true; });
      }

      private void Read(System.IO.Stream stream, System.Threading.CancellationToken stop) {
        var buffer = new byte[0x1_0000];
        using (stream) {
          try {
            while (true) {
              // Not Read: a blocked Read cannot be interrupted, not even by disposing of the stream.
              int n = stream.ReadAsync(buffer, stop).AsTask().GetAwaiter().GetResult();
              if (n == 0) { return; }
              if (!attempt.HasRoomFor(n)) { attempt.End(Plus.Process.Error.create_TooMuchOutput(attempt.Most)); return; }
              all.Write(buffer, 0, n);
              System.Threading.Interlocked.Add(ref count, n);
            }
          } catch (System.OperationCanceledException) { }
        }
      }

      public long Count => System.Threading.Interlocked.Read(ref count);

      public byte[] Bytes => all.ToArray();   // once Done
    }

    private static bool WriteInput(System.IO.Stream stream, byte[] input, System.Threading.CancellationToken stop) {
      try {
        using (stream) { stream.WriteAsync(input, stop).AsTask().GetAwaiter().GetResult(); }
        return true;
      } catch (System.Exception) {
        return false;   // the program ended without reading everything, which is its right
      }
    }

    private static int Left(System.Diagnostics.Stopwatch clock, long limit) {
      return limit < 0 ? -1 : (int)System.Math.Clamp(limit - clock.ElapsedMilliseconds, 0, int.MaxValue);
    }

    public static Std.Wrappers._IResult<Output, Error> Run(DString command, Dafny.ISequence<DString> arguments,
                                                          Plus.Process._IOptions options) {
      return With(command, arguments, options, true, info => new Attempt(info, options).Finish());
    }

    public static Std.Wrappers._IResult<Plus.Process.Work, Error> Launch(DString command, Dafny.ISequence<DString> arguments,
                                                                         Plus.Process._IOptions options) {
      return With(command, arguments, options, true, info => Std.Wrappers.Result<Plus.Process.Work, Error>.create_Success(Begun(info, options)));
    }

    public static Std.Wrappers._IResult<Output, Error> RunUntil(DString command, Dafny.ISequence<DString> arguments,
                                                               Plus.Process._IOptions options, Plus.Shared.Cell<bool> stop) {
      return With(command, arguments, options, true, info => {
        if (stop.Read()) { return Refuse(Plus.Process.Error.create_Stopped()); }
        var work = Begun(info, options);
        while (!work.result.Wait(20)) { if (stop.Read()) { work.Stop(); } }
        return work.Wait();
      });
    }

    private static Plus.Process.Work Begun(System.Diagnostics.ProcessStartInfo info, Plus.Process._IOptions options) {
      var attempt = new Attempt(info, options);
      var result = Start(() => {
        try { return attempt.Finish(); }
        catch (System.Exception e) { return Refuse(Plus.Process.Error.create_Other(Interop.ToDafny(e.Message))); }
      });
      return new Plus.Process.Work { result = result, stop = attempt.Stop };
    }

    public static Std.Wrappers._IResult<Plus.Process.Running, Error> Begin(DString command, Dafny.ISequence<DString> arguments,
                                                                           Plus.Process._IOptions options) {
      return With(command, arguments, options, false, info => {
        var process = new System.Diagnostics.Process { StartInfo = info };
        SystemInterop.HandleBrokenPipes();
        try { process.Start(); } catch (System.Exception) { process.Dispose(); throw; }
        return Std.Wrappers.Result<Plus.Process.Running, Error>.create_Success(new Plus.Process.Running { process = process });
      });
    }

    public static Std.Wrappers._IResult<Plus.Process.Talking, Error> Talk(DString command, Dafny.ISequence<DString> arguments,
                                                                          Plus.Process._IOptions options) {
      return With(command, arguments, options, true, info => {
        info.RedirectStandardError = false;
        info.StandardInputEncoding = info.StandardOutputEncoding = new System.Text.UTF8Encoding(false);
        var process = new System.Diagnostics.Process { StartInfo = info };
        SystemInterop.HandleBrokenPipes();
        try { process.Start(); } catch (System.Exception) { process.Dispose(); throw; }
        return Std.Wrappers.Result<Plus.Process.Talking, Error>.create_Success(new Plus.Process.Talking().With(process));
      });
    }

    // What to start, for `start`. `isRead`: this program writes its input and reads its output.
    private static Std.Wrappers._IResult<T, Error> With<T>(DString command, Dafny.ISequence<DString> arguments, Plus.Process._IOptions options,
        bool isRead, System.Func<System.Diagnostics.ProcessStartInfo, Std.Wrappers._IResult<T, Error>> start) {
      Std.Wrappers._IResult<T, Error> Refuse(Error error) { return Std.Wrappers.Result<T, Error>.create_Failure(error); }
      DString subject = command;   // what NotFound and PermissionDenied are about
      try {
        var program = Interop.ToNet(command);
        if (program == "" || program.Contains('\0')) { return Refuse(Plus.Process.Error.create_InvalidArgument()); }
        var info = new System.Diagnostics.ProcessStartInfo {
          UseShellExecute = false, CreateNoWindow = isRead,
          RedirectStandardInput = isRead, RedirectStandardOutput = isRead, RedirectStandardError = isRead
        };
        foreach (var argument in Interop.Read(arguments)) {
          var text = Interop.ToNet(argument);
          if (text.Contains('\0')) { return Refuse(Plus.Process.Error.create_InvalidArgument()); }
          info.ArgumentList.Add(text);
        }
        foreach (var name in Interop.Read(options.dtor_without)) { info.Environment.Remove(Interop.ToNet(name)); }
        foreach (var variable in options.dtor_environment.ItemEnumerable) {
          string name = Interop.ToNet(variable.Car), value = Interop.ToNet(variable.Cdr);
          if (name == "" || name.Contains('=') || name.Contains('\0') || value.Contains('\0')) {
            return Refuse(Plus.Process.Error.create_InvalidArgument());
          }
          info.Environment[name] = value;
        }
        if (options.dtor_workingDirectory.is_Some) {
          var directory = Interop.ToNet(options.dtor_workingDirectory.dtor_value);
          if (directory == "" || directory.Contains('\0')) {
            return Refuse(Plus.Process.Error.create_InvalidArgument());
          }
          if (!System.IO.Directory.Exists(directory)) {
            return Refuse(Plus.Process.Error.create_NotFound(options.dtor_workingDirectory.dtor_value));
          }
          info.WorkingDirectory = directory;
        }
        info.Environment.TryGetValue("PATH", out var path);   // with options.environment applied
        var file = FindProgram(program, path, out var denied);
        if (file == null) {
          return Refuse(denied ? Plus.Process.Error.create_PermissionDenied(command)
                               : Plus.Process.Error.create_NotFound(command));
        }
        info.FileName = file;
        return start(info);
      } catch (System.ComponentModel.Win32Exception e) {
        // errno on Unix, the system error code on Windows: 2 (no such file) and 13 / 5 (access denied)
        return Refuse(e.NativeErrorCode == 2 ? Plus.Process.Error.create_NotFound(subject)
                    : e.NativeErrorCode == 13 || e.NativeErrorCode == 5 ? Plus.Process.Error.create_PermissionDenied(subject)
                    : Plus.Process.Error.create_Other(Interop.ToDafny(e.Message)));
      } catch (System.Exception e) {
        return Refuse(Plus.Process.Error.create_Other(Interop.ToDafny(e.Message)));
      }
    }

    // A program that was started, until there is its output or a reason why there will be none.
    private sealed class Attempt {
      private const int ToEnd = 1000;   // milliseconds for a program that was told to end: one of another user, as with sudo, goes on
      private readonly System.Diagnostics.Process process;
      private readonly System.Diagnostics.Stopwatch clock = System.Diagnostics.Stopwatch.StartNew();
      private readonly System.Threading.CancellationTokenSource stop = new System.Threading.CancellationTokenSource();
      private readonly Reader output, errors;
      private readonly System.Threading.Tasks.Task writer, readers;
      private readonly long limit;
      public readonly System.Numerics.BigInteger Most;   // negative: no limit
      private long total;
      private Error reason;      // why it was ended; the first one counts
      private bool isSettled;    // the result is there, so nobody can end it any more

      public Attempt(System.Diagnostics.ProcessStartInfo info, Plus.Process._IOptions options) {
        var (time, most) = (options.dtor_timeoutMilliseconds, options.dtor_mostOutput);
        limit = time.is_None ? -1 : (long)System.Numerics.BigInteger.Min(time.dtor_value, int.MaxValue);
        Most = most.is_None ? -1 : most.dtor_value;
        var input = Interop.Read(options.dtor_input);
        process = new System.Diagnostics.Process { StartInfo = info };
        SystemInterop.HandleBrokenPipes();
        try { process.Start(); } catch (System.Exception) { process.Dispose(); throw; }
        // All three at the same time: a program blocks when nobody empties its output.
        output = new Reader(this, process.StandardOutput.BaseStream, stop.Token);
        errors = new Reader(this, process.StandardError.BaseStream, stop.Token);
        writer = Start(() => WriteInput(process.StandardInput.BaseStream, input, stop.Token));
        readers = System.Threading.Tasks.Task.WhenAll(output.Done, errors.Done);
      }

      public bool HasRoomFor(int n) { return System.Threading.Interlocked.Add(ref total, n) <= Most || Most.Sign < 0; }

      // Kills it, and lets nobody wait for what its output is still held by.
      public void End(Error why) {
        lock (stop) {
          if (isSettled || reason != null) { return; }
          reason = why;
          try { process.Kill(entireProcessTree: true); } catch (System.Exception) { }
          stop.Cancel();
        }
      }

      // Not when it has ended by itself and its output is there: then that is the result, also when Finish has not seen it yet.
      public void Stop() {
        lock (stop) {
          if (!isSettled && readers.IsCompleted && HasEnded()) { isSettled = true; }
          End(Plus.Process.Error.create_Stopped());
        }
      }

      private bool HasEnded() { try { return process.HasExited; } catch (System.Exception) { return false; } }

      // Whether the program itself ends in time. WaitForExit does not hear of End, so it is asked again ten times in a second.
      private bool Ends() {
        while (true) {
          int left = Left(clock, limit);
          if (process.WaitForExit(left < 0 ? 100 : System.Math.Min(left, 100))) { return true; }
          if (reason != null) { return process.WaitForExit(ToEnd); }
          if (left == 0) { return false; }
        }
      }

      public Std.Wrappers._IResult<Output, Error> Finish() {
        try {
          if (!Ends()) { End(Plus.Process.Error.create_Timeout()); }
          // The output ends when every program that holds it has ended, not only the first one. At the
          // limit, take what there is: the program itself did end in time.
          else if (!readers.Wait(Left(clock, limit))) { WaitUntilQuiet(readers, output, errors); }
          lock (stop) { isSettled = true; }
          if (reason != null) { return Refuse(reason); }
          stop.Cancel();
          readers.Wait();
          // Read while the last bytes were on their way.
          if (Most.Sign >= 0 && System.Threading.Interlocked.Read(ref total) > Most) { return Refuse(Plus.Process.Error.create_TooMuchOutput(Most)); }
          return Std.Wrappers.Result<Output, Error>.create_Success(Plus.Process.Output.create(
            process.ExitCode, Interop.Own(output.Bytes), Interop.Own(errors.Bytes)));
        } finally {
          // After this the three tasks end by themselves; nothing stays behind.
          lock (stop) { isSettled = true; }
          stop.Cancel();
          System.Threading.Tasks.Task.WhenAll(readers, writer)
            .ContinueWith(t => { var _ = t.Exception; process.Dispose(); stop.Dispose(); });
        }
      }
    }

    // What the program wrote just before it ended may still be on its way to the readers.
    private static void WaitUntilQuiet(System.Threading.Tasks.Task readers, Reader output, Reader errors) {
      var clock = System.Diagnostics.Stopwatch.StartNew();
      long before;
      do {
        before = output.Count + errors.Count;
      } while (!readers.Wait(50) && output.Count + errors.Count != before && clock.ElapsedMilliseconds < 1000);
    }
  }
}

namespace Plus.Process {
  public partial class Work {
    internal System.Threading.Tasks.Task<Std.Wrappers._IResult<_IOutput, _IError>> result;
    internal System.Action stop;

    public Std.Wrappers._IResult<_IOutput, _IError> Wait() { return result.GetAwaiter().GetResult(); }

    public Std.Wrappers._IOption<Std.Wrappers._IResult<_IOutput, _IError>> WaitFor(System.Numerics.BigInteger milliseconds) {
      return result.Wait((int)System.Numerics.BigInteger.Min(milliseconds, int.MaxValue))
        ? Std.Wrappers.Option<Std.Wrappers._IResult<_IOutput, _IError>>.create_Some(Wait())
        : Std.Wrappers.Option<Std.Wrappers._IResult<_IOutput, _IError>>.create_None();
    }

    public void Stop() { stop(); }
  }

  public partial class Running {
    internal System.Diagnostics.Process process;

    public System.Numerics.BigInteger Wait() {
      process.WaitForExit();
      return process.ExitCode;
    }

    public bool HasEnded() { return process.HasExited; }

    public void Stop() {
      try { process.Kill(entireProcessTree: true); } catch (System.Exception) { }
    }
  }

  public partial class Talking {
    private System.Diagnostics.Process process;
    private System.Threading.Thread reader;
    // The lines that nobody has heard yet, and null after the last one.
    private readonly System.Collections.Concurrent.BlockingCollection<string> lines = new();

    internal Talking With(System.Diagnostics.Process it) {
      process = it;
      var output = it.StandardOutput;
      reader = new System.Threading.Thread(() => {
        try {
          for (string line; (line = output.ReadLine()) != null;) { lines.Add(line); }
        } catch (System.Exception) { }
        // Here and not in Stop: to close what is being read waits for the other end, which something may hold that the program began and left.
        try { output.Dispose(); } catch (System.Exception) { }
        lines.Add(null);
      }) { IsBackground = true };
      reader.Start();
      return this;
    }

    public bool Say(Dafny.ISequence<Dafny.Rune> line) {
      try {
        process.StandardInput.Write(Plus.Interop.ToNet(line) + "\n");
        process.StandardInput.Flush();
        return true;
      } catch (System.Exception) { return false; }
    }

    public Std.Wrappers._IResult<Std.Wrappers._IOption<Dafny.ISequence<Dafny.Rune>>, _IError> Hear(System.Numerics.BigInteger milliseconds) {
      if (!lines.TryTake(out var line, (int)System.Numerics.BigInteger.Min(milliseconds, int.MaxValue))) {
        return Std.Wrappers.Result<Std.Wrappers._IOption<Dafny.ISequence<Dafny.Rune>>, _IError>.create_Failure(Error.create_Timeout());
      }
      if (line == null) { lines.Add(null); }
      return Std.Wrappers.Result<Std.Wrappers._IOption<Dafny.ISequence<Dafny.Rune>>, _IError>.create_Success(line == null
        ? Std.Wrappers.Option<Dafny.ISequence<Dafny.Rune>>.create_None()
        : Std.Wrappers.Option<Dafny.ISequence<Dafny.Rune>>.create_Some(Plus.Interop.ToDafny(line)));
    }

    public void Stop() {
      try { process.StandardInput.Close(); } catch (System.Exception) { }
      try { if (!process.WaitForExit(5000)) { process.Kill(entireProcessTree: true); } } catch (System.Exception) { }
      // What it said can still be heard.
      reader.Join(1000);
      process.Dispose();
    }
  }
}
