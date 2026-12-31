// programs log|json                  writes 300,000 lines of a log to standard error
// programs pack|unpack FILE FOLDER   makes an archive of the folder, or unpacks it there
// Prints how many milliseconds it took. peers/ has the same in other languages.
module BenchPrograms {
  import opened Std.Wrappers
  import Plus.Archive
  import Plus.Clock
  import Plus.Env
  import Plus.Log

  method Main(args: seq<string>) decreases * {
    if |args| < 2 { print "programs log|json|pack|unpack\n"; Env.Exit(1); }
    var start := Clock.Monotonic();
    var r: Result<(), string> := Success(());
    if args[1] == "log" || args[1] == "json" {
      var log := Log.Log(shape := if args[1] == "json" then Log.JsonLines else Log.Readable).With([Log.Text("service", "notes")]);
      for i := 0 to 300_000 { log.Info("note saved", [Log.Number("id", i), Log.Text("title", "a title of it"), Log.Flag("done", true)]); }
    } else if |args| == 4 && args[1] == "pack" {
      r := Archive.Create(args[2], args[3]);
    } else if |args| == 4 {
      r := Archive.Extract(args[2], args[3]);
    }
    var end := Clock.Monotonic();
    if r.Failure? { print r.error, "\n"; Env.Exit(1); }
    print Clock.MillisecondsBetween(start, end), "\n";
  }
}
