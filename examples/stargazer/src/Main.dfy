// stargazer: a logbook for the night sky, in a window of its own. The sky is drawn by the GPU, and the logbook is a SQLite file.
//   stargazer [auto | always | never]     when to use the GPU; DATABASE names another file
module Main_ {
  import opened Std.BoundedInts
  import opened Std.Wrappers
  import Desk
  import Log
  import Plus.Console
  import Plus.Db
  import Plus.Desktop
  import Plus.Env
  import Plus.Http.Assets
  import Plus.Sqlite
  import Plus.Web

  method Show(gpu: Desktop.Gpu) returns (r: Result<(), string>)
    decreases *
  {
    var place := Desktop.DataFolder("stargazer");
    var folder :- Named(place);
    var other := Env.Get("DATABASE");
    var database := Sqlite.Open(other.GetOr(folder + "/observations.db"));
    var db :- database.MapFailure((error: Db.Error) => Db.Describe(error));
    var site :- Web.NewSite(Log.LogApp, Some(db));
    var files :- Assets.Load("web");
    var window := Desktop.New(Desktop.Options("Stargazer", width := 1120, height := 720, minWidth := 720, minHeight := 480,
                                              gpu := gpu, data := "stargazer", icon := Icon(files)));
    var page := new Assets.Folder(files, Some(site));
    var desk := new Desk.Handler(window, site, page);
    var ended := window.Run(Desktop.Served(desk));
    r := Named(ended);
    db.Close();
  }

  function Named<T>(r: Result<T, Desktop.Error>): Result<T, string> { r.MapFailure((error: Desktop.Error) => Desktop.Describe(error)) }

  function Icon(files: Assets.Files): seq<uint8> { if "icon.png" in files then files["icon.png"] else [] }

  method Main()
    decreases *
  {
    var arguments := Env.Args();
    var gpus := map["auto" := Desktop.Auto, "always" := Desktop.Always, "never" := Desktop.Never];
    if |arguments| > 1 || (|arguments| == 1 && arguments[0] !in gpus) {
      var _ := Console.WriteErrorLine("usage: stargazer [auto | always | never]");
      Env.Exit(64);
    }
    var ended := Show(if arguments == [] then Desktop.Auto else gpus[arguments[0]]);
    if ended.Failure? {
      var _ := Console.WriteErrorLine("stargazer: " + ended.error);
      Env.Exit(1);
    }
  }
}
