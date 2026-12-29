// Notes as a web service, with documentation at /docs and tools for language models at /mcp.
//   DATABASE     a file for SQLite (default: notes.db)
//   PORT         default 8080
//   HOST_NAMES   other names of this server, such as notes.example.com, when a proxy sends them
module Main_ {
  import Plus.Console
  import Plus.Env
  import Plus.Sqlite
  import Plus.Web
  import NotesApi

  method Main()
    decreases *
  {
    var arguments := Env.Args();
    if arguments != [] {
      var _ := Console.WriteErrorLine("usage: set DATABASE, PORT and HOST_NAMES in the environment, and give no arguments");
      Env.Exit(64);
    }
    var file := Env.Get("DATABASE");
    var db := Sqlite.Open(file.GetOr("notes.db"));
    Web.StartWith(NotesApi.NotesApp, db);
  }
}
