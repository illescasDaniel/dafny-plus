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
    private static string FindProgram(string command, out bool denied) {
      denied = false;
      if (System.OperatingSystem.IsWindows()) { return command; }
      var candidates = new System.Collections.Generic.List<string>();
      if (command.Contains('/')) {
        candidates.Add(System.IO.Path.GetFullPath(command));
      } else {
        foreach (var directory in (System.Environment.GetEnvironmentVariable("PATH") ?? "").Split(':')) {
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

    private static byte[] ReadAll(System.IO.Stream stream) {
      using (var all = new System.IO.MemoryStream()) {
        stream.CopyTo(all);
        return all.ToArray();
      }
    }

    private static bool WriteInput(System.IO.Stream stream, byte[] input) {
      try {
        using (stream) { stream.Write(input, 0, input.Length); }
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
      DString subject = command;   // what NotFound and PermissionDenied are about
      try {
        var program = Interop.ToNet(command);
        if (program == "" || program.Contains('\0')) { return Refuse(Plus.Process.Error.create_InvalidArgument()); }
        var info = new System.Diagnostics.ProcessStartInfo {
          UseShellExecute = false, CreateNoWindow = true,
          RedirectStandardInput = true, RedirectStandardOutput = true, RedirectStandardError = true
        };
        foreach (var argument in arguments.Elements) {
          var text = Interop.ToNet(argument);
          if (text.Contains('\0')) { return Refuse(Plus.Process.Error.create_InvalidArgument()); }
          info.ArgumentList.Add(text);
        }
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
        var file = FindProgram(program, out var denied);
        if (file == null) {
          return Refuse(denied ? Plus.Process.Error.create_PermissionDenied(command)
                               : Plus.Process.Error.create_NotFound(command));
        }
        info.FileName = file;
        var limit = options.dtor_timeoutMilliseconds;
        return Finish(info, options.dtor_input.CloneAsArray(),
          limit.is_None ? -1 : (long)System.Numerics.BigInteger.Min(limit.dtor_value, int.MaxValue));
      } catch (System.ComponentModel.Win32Exception e) {
        // errno on Unix, the system error code on Windows: 2 (no such file) and 13 / 5 (access denied)
        return Refuse(e.NativeErrorCode == 2 ? Plus.Process.Error.create_NotFound(subject)
                    : e.NativeErrorCode == 13 || e.NativeErrorCode == 5 ? Plus.Process.Error.create_PermissionDenied(subject)
                    : Plus.Process.Error.create_Other(Interop.ToDafny(e.Message)));
      } catch (System.Exception e) {
        return Refuse(Plus.Process.Error.create_Other(Interop.ToDafny(e.Message)));
      }
    }

    private static Std.Wrappers._IResult<Output, Error> Finish(System.Diagnostics.ProcessStartInfo info, byte[] input,
                                                              long limit) {
      var process = new System.Diagnostics.Process { StartInfo = info };
      var clock = System.Diagnostics.Stopwatch.StartNew();
      try { process.Start(); } catch (System.Exception) { process.Dispose(); throw; }
      // All three at the same time: a program blocks when nobody empties its output.
      var output = Start(() => ReadAll(process.StandardOutput.BaseStream));
      var errors = Start(() => ReadAll(process.StandardError.BaseStream));
      Start(() => WriteInput(process.StandardInput.BaseStream, input));
      var readers = System.Threading.Tasks.Task.WhenAll(output, errors);
      try {
        // The output ends when every program that holds it has ended, not only the first one.
        if (process.WaitForExit(Left(clock, limit)) && readers.Wait(Left(clock, limit))) {
          return Std.Wrappers.Result<Output, Error>.create_Success(Plus.Process.Output.create(
            process.ExitCode, Interop.ToDafny(output.Result), Interop.ToDafny(errors.Result)));
        }
        try { process.Kill(entireProcessTree: true); } catch (System.Exception) { }
        return Refuse(Plus.Process.Error.create_Timeout());
      } finally {
        // Not here: Dispose waits for a reader that is still blocked, as it can be after a timeout.
        readers.ContinueWith(t => { var _ = t.Exception; process.Dispose(); });
      }
    }
  }
}
