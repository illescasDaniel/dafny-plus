// stargazer: a logbook for the night sky, in a window of its own. The sky is drawn by the GPU, and the logbook is a SQLite file.
//   stargazer [auto | always | never]     when to use the GPU; DATABASE names another file
module Main_ {
  import opened Std.BoundedInts
  import opened Std.Wrappers
  import Desk
  import DeskDerived
  import Log
  import Plus.Console
  import Plus.Db
  import Plus.Desktop
  import Plus.Env
  import Plus.Http.Assets
  import Plus.Sqlite
  import Plus.Web

  method Run(gpu: Desktop.Gpu) returns (r: Result<(), string>)
    decreases *
  {
    var place := Desktop.DataFolder("stargazer");
    var folder :- place.MapFailure((error: Desktop.Error) => Desktop.Describe(error));
    var other := Env.Get("DATABASE");
    var database := Sqlite.Open(other.GetOr(folder + "/observations.db"));
    var db :- database.MapFailure((error: Db.Error) => Db.Describe(error));
    var site :- Web.NewSite(Log.LogApp, Some(db));
    var files :- Assets.Load("web");
    var icon := if "icon.png" in files then files["icon.png"] else [];
    Desktop.Start(Desktop.Options("Stargazer", width := 1120, height := 720, minWidth := 720, minHeight := 480, gpu := gpu, data := "stargazer", icon := icon),
                  DeskDerived.Calls(), answer := Desk.Answer, site := Some(site), menu := Desk.Menu(), tray := Some(Desk.InTray(icon)));
    db.Close();
    return Success(());
  }

  method Main()
    decreases *
  {
    var arguments := Env.Args();
    var gpus := map["auto" := Desktop.Auto, "always" := Desktop.Always, "never" := Desktop.Never];
    if |arguments| > 1 || (|arguments| == 1 && arguments[0] !in gpus) {
      var _ := Console.WriteErrorLine("usage: stargazer [auto | always | never]");
      Env.Exit(64);
    }
    var ended := Run(if arguments == [] then Desktop.Auto else gpus[arguments[0]]);
    if ended.Failure? {
      var _ := Console.WriteErrorLine("Stargazer: " + ended.error);
      Env.Exit(1);
    }
  }
}
