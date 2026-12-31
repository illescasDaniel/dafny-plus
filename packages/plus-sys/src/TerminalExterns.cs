// Externs of Plus.Terminal (Terminal.dfy). Every method catches all exceptions.
namespace Plus {
  using DString = Dafny.ISequence<Dafny.Rune>;
  using Error = Plus.Console._IError;
  using Line = Std.Wrappers.Result<Std.Wrappers._IOption<Dafny.ISequence<Dafny.Rune>>, Plus.Console._IError>;

  public static class TerminalExterns {
    public static bool IsTerminal(Plus.Terminal._IStream stream) {
      try {
        if (stream.is_StandardInput) { return !System.Console.IsInputRedirected; }
        bool isError = stream.is_StandardError;
        return !(isError ? System.Console.IsErrorRedirected : System.Console.IsOutputRedirected) && (!System.OperatingSystem.IsWindows() || KnowsCodes(isError));
      } catch (System.Exception) { return false; }
    }

    // The console of Windows shows the codes for colours only when it is asked to understand them.
    private static bool KnowsCodes(bool isError) {
      var handle = GetStdHandle(isError ? -12 : -11);
      return GetConsoleMode(handle, out uint mode) && ((mode & 4) != 0 || SetConsoleMode(handle, mode | 4));
    }

    [System.Runtime.InteropServices.DllImport("kernel32")]
    private static extern System.IntPtr GetStdHandle(int which);
    [System.Runtime.InteropServices.DllImport("kernel32")]
    private static extern bool GetConsoleMode(System.IntPtr handle, out uint mode);
    [System.Runtime.InteropServices.DllImport("kernel32")]
    private static extern bool SetConsoleMode(System.IntPtr handle, uint mode);

    // Contract: more than 0.
    public static System.Numerics.BigInteger WindowWidth() {
      try {
        int width = System.Console.WindowWidth;
        if (width > 0) { return width; }
      } catch (System.Exception) { }
      try {
        if (int.TryParse(System.Environment.GetEnvironmentVariable("COLUMNS"), out int columns) && columns > 0) { return columns; }
      } catch (System.Exception) { }
      return 80;
    }

    public static Std.Wrappers._IResult<Std.Wrappers._IOption<DString>, Error> ReadSecret() {
      try {
        if (System.Console.IsInputRedirected) { return ConsoleExterns.ReadLine(); }
        ConsoleExterns.FlushOutput();
        var typed = new System.Text.StringBuilder();
        while (true) {
          var key = System.Console.ReadKey(true);
          bool isControl = key.Modifiers == System.ConsoleModifiers.Control;   // with Alt it is AltGr, which makes characters
          if (key.Key == System.ConsoleKey.Enter) { break; }
          if (isControl && key.Key == System.ConsoleKey.D) {
            if (typed.Length > 0) { continue; }
            ConsoleExterns.WriteError(Interop.ToDafny("\n"));
            return Line.create_Success(Std.Wrappers.Option<DString>.create_None());
          }
          if (isControl && key.Key == System.ConsoleKey.U) { typed.Clear(); }
          else if (key.Key == System.ConsoleKey.Backspace) {
            if (typed.Length > 0) { typed.Length -= typed.Length > 1 && char.IsLowSurrogate(typed[typed.Length - 1]) ? 2 : 1; }
          } else if (!char.IsControl(key.KeyChar)) { typed.Append(key.KeyChar); }
        }
        ConsoleExterns.WriteError(Interop.ToDafny("\n"));
        return Line.create_Success(Std.Wrappers.Option<DString>.create_Some(Interop.ToDafny(typed.ToString())));
      } catch (System.Exception e) {
        return Line.create_Failure(Plus.Console.Error.create_IoError(Interop.ToDafny(e.Message)));
      }
    }
  }
}
