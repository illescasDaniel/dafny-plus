// Notes as a web service, with documentation at /docs and tools for language models at /mcp.
//   NOTES_DATABASE   a file for SQLite (default: notes.db)
//   NOTES_PORT       default 8080
module Main_ {
  import opened Std.Wrappers
  import Plus.Console
  import Plus.Env
  import Plus.Format
  import Plus.Http.Middleware
  import Plus.Http.Server
  import Plus.Mcp
  import Plus.Parse
  import Plus.Sqlite
  import Notes

  method Main()
    decreases *
  {
    var ended := Run();
    if ended.Failure? {
      var _ := Console.WriteErrorLine("notes: " + ended.error);
      Env.Exit(1);
    }
  }

  // Serves until the process is asked to end.
  method Run() returns (r: Result<(), string>)
    decreases *
  {
    var file := Env.Get("NOTES_DATABASE");
    var portText := Env.Get("NOTES_PORT");
    var port := Parse.Nat(portText.GetOr("8080"));
    if port.Failure? { return Failure("NOTES_PORT is not a number"); }
    var db := Sqlite.Open(file.GetOr("notes.db"));
    if db.Failure? { return Failure("database: " + Notes.ErrorText(db.error)); }
    var app :- Notes.NewApp(db.value);
    var mcp := Mcp.New(app, "The notes of the user.");
    if mcp.Failure? { return Failure(if mcp.error == [] then "wrong tools" else Mcp.DescribeMistake(mcp.error[0])); }
    var logged := new Middleware.Logged(mcp.value);
    var _ := Console.WriteErrorLine("notes: http://127.0.0.1:" + Format.Nat(port.value) + "/docs");
    var stopped := Server.ServeHandler(Server.Local(port.value), logged);
    db.value.Close();
    return match stopped
      case Stopped => Success(())
      case AddressInUse => Failure("the port is in use")
      case _ => Failure("the server stopped");
  }
}
