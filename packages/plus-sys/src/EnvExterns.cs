// Externs of Plus.Env (Env.dfy). Every method catches all exceptions.
namespace Plus {
  using DString = Dafny.ISequence<Dafny.Rune>;
  using Error = Plus.Env._IError;

  public static class EnvExterns {
    public static Std.Wrappers._IOption<DString> Get(DString name) {
      try {
        var value = System.Environment.GetEnvironmentVariable(Interop.ToNet(name));
        if (value != null) { return Std.Wrappers.Option<DString>.create_Some(Interop.ToDafny(value)); }
      } catch (System.Exception) { }
      return Std.Wrappers.Option<DString>.create_None();
    }

    public static Dafny.IMap<DString, DString> All() {
      var pairs = new System.Collections.Generic.List<Dafny.IPair<DString, DString>>();
      try {
        foreach (System.Collections.DictionaryEntry entry in System.Environment.GetEnvironmentVariables()) {
          pairs.Add(new Dafny.Pair<DString, DString>(
            Interop.ToDafny((string)entry.Key), Interop.ToDafny((string)entry.Value)));
        }
      } catch (System.Exception) { }
      return Dafny.Map<DString, DString>.FromCollection(pairs);
    }

    public static Plus.Env._IPlatform RunsOn() =>
      System.OperatingSystem.IsLinux() ? Plus.Env.Platform.create_Linux()
      : System.OperatingSystem.IsMacOS() ? Plus.Env.Platform.create_MacOS()
      : System.OperatingSystem.IsWindows() ? Plus.Env.Platform.create_Windows()
      : Plus.Env.Platform.create_Other();

    public static Dafny.ISequence<DString> Args() {
      var arguments = new System.Collections.Generic.List<DString>();
      try {
        var all = System.Environment.GetCommandLineArgs();   // [0] is the program
        for (int i = 1; i < all.Length; i++) { arguments.Add(Interop.ToDafny(all[i])); }
      } catch (System.Exception) { }
      return Interop.Own(arguments.ToArray());
    }

    public static DString ProgramFolder() {
      try { return Interop.ToDafny(System.AppContext.BaseDirectory); } catch (System.Exception) { return Interop.ToDafny(""); }
    }

    // Contract: never returns.
    public static void Exit(byte code) {
      ConsoleExterns.FlushOutput();
      try { System.Console.Error.Flush(); } catch (System.Exception) { }
      System.Environment.Exit(code);
      while (true) { System.Threading.Thread.Sleep(System.Threading.Timeout.Infinite); }
    }

    public static Std.Wrappers._IResult<DString, Error> CurrentDirectory() {
      try {
        return Std.Wrappers.Result<DString, Error>.create_Success(
          Interop.ToDafny(System.IO.Directory.GetCurrentDirectory()));
      } catch (System.Exception e) {
        Error error =
          e is System.IO.FileNotFoundException || e is System.IO.DirectoryNotFoundException
            ? Plus.Env.Error.create_NotFound()
          : e is System.UnauthorizedAccessException
            ? Plus.Env.Error.create_PermissionDenied()
            : Plus.Env.Error.create_Unavailable(Interop.ToDafny(e.Message));
        return Std.Wrappers.Result<DString, Error>.create_Failure(error);
      }
    }
  }
}
