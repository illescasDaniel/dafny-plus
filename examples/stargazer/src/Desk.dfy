// What a page cannot do and a program can: dialogs, files, more windows. The page calls these: `await dafny.importFiles()`.
module Desk {
  import opened LogModel
  import opened LogModelDerived
  import opened Plus.Desktop
  import opened Plus.Http.Message
  import opened Std.BoundedInts
  import opened Std.Wrappers
  import Plus.DesktopRules
  import Plus.Json
  import Plus.Path
  import Plus.Schema
  import Plus.Text

  // ---- the logbook. The page reads it with `fetch`, and changes it here, so that all windows hear of it.

  function {:call} Add(it: NewObservation): Task<()> { Write(it).And(Tell("changed")) }

  function {:call} Remove(id: nat): Task<()> { Fetch(Nothing(), DELETE, "/observations/" + Json.Write(Json.Number(id, 0))).And(Tell("changed")) }

  function Write(it: NewObservation): Task<Observation> {
    Fetch(ObservationSchema(), POST, "/observations", Schema.ToText(NewObservationSchema(), it))
  }

  // ---- text files as observations: the first line is the name

  // How many were added.
  function {:call} ImportFiles(): Task<nat> {
    ChooseFiles("Import observations", filters := [Filter("Text", ["txt", "md"])]).Then((paths: seq<string>) => if paths == [] then Done(0) else ImportAll(paths))
  }

  function ImportAll(paths: seq<string>): Task<nat> {
    Looking().Then((at: (nat, nat)) => ForEach(Beside(paths, at.0), (file: (string, nat)) => Import(file.0, file.1, at.1)))
      .And(Tell("changed")).As<nat>(|paths|)
      .Else((message: string) => Tell("changed").And(Stop(message + " The files before it were added.")))
  }

  // Where they were seen is not in the files, so that is where the user looks. The page knows it.
  function Looking(): Task<(nat, nat)> {
    Evaluate("sky.looking()").Map((it: Json.Json) =>
      match Schema.ListOf(Schema.Nats()).read(it) case Success(two) => (if |two| == 2 then (two[0], two[1]) else (0, 45)) case Failure(_) => (0, 45))
  }

  // One beside the other.
  function Beside(paths: seq<string>, azimuth: nat): seq<(string, nat)> { seq(|paths|, i requires 0 <= i < |paths| => (paths[i], azimuth + 8 * i)) }

  function Import(path: string, azimuth: nat, altitude: nat): Task<Observation> {
    ReadText(path).Then((text: string) =>
      match FromText(text, azimuth, altitude)
      case None => Stop(Path.FileName(path) + " has no name in its first line.")
      case Some(it) => Write(it))
  }

  function FromText(text: string, azimuth: nat, altitude: nat): Option<NewObservation> {
    var lines := Text.Split(Text.Trim(text), '\n');
    var name := Text.Trim(lines[0]);
    if name == "" then None
    else Some(NewObservation(name[..Smaller(|name|, 80)], Rest(lines), azimuth % 360, Smaller(altitude, 90)))
  }

  function Smaller(a: nat, b: nat): nat { if a < b then a else b }

  function Rest(lines: seq<string>): string
    requires |lines| > 0
  {
    var note := Text.Trim(Text.Join(lines[1..], "\n"));
    note[..Smaller(|note|, 2000)]
  }

  // ---- the window

  // Ends when that window is closed. Others are answered in the meantime.
  function {:call} Open(id: nat): Task<()> {
    OpenWindow(Options("Observation", width := 420, height := 360, data := "stargazer"), "/one.html?id=" + Json.Write(Json.Number(id, 0)))
  }

  function {:call} Fill(full: bool): Task<()> { Reshape(if full then Fullscreen else Normal) }

  function {:call} Count(observations: nat): Task<()> {
    SetTitle(if observations == 0 then "Stargazer" else "Stargazer (" + Json.Write(Json.Number(observations, 0)) + ")")
  }

  function {:call} WhoDraws(): Task<Drawing> { Graphics().Map((it: DesktopRules.Graphics) => Drawing(it.webgl, it.webgpu, it.IsSoftware())) }

  // ---- bytes, which are no JSON: the page sends the picture with `fetch`

  function Answer(request: Request): Option<Task<Response>> {
    if (request.verb, request.path) == (POST, "/picture") then Some(SavePicture(request.body)) else None
  }

  // Answers where it is, or nothing when the user changed their mind.
  function SavePicture(picture: seq<uint8>): Task<Response> {
    ChooseNewFile("sky.png", "Save the picture", filters := [Filter("PNG picture", ["png"])]).Then((path: Option<string>) =>
      if path.None? then Done(EmptyResponse(204))
      else WriteBytes(path.value, picture).As(TextResponse(200, path.value)))
  }

  // ---- the menu. What the page has to do, it hears as an event.

  function Menu(): seq<Item> {
    [Submenu("Logbook", [Item("Import text files…", Tell("import"), key := "Ctrl+I"), Item("Save a picture of the sky…", Tell("picture"), key := "Ctrl+S"),
                         Line, Command(DesktopRules.Quit)]),
     Submenu("Edit", [Command(DesktopRules.Undo), Command(DesktopRules.Redo), Line, Command(DesktopRules.Cut), Command(DesktopRules.Copy),
                      Command(DesktopRules.Paste), Command(DesktopRules.SelectAll)]),
     Submenu("View", [Item("Fill the screen", Tell("fill"), key := "F11")])]
  }

  // Next to the clock: write something down without looking for the window first.
  function InTray(icon: seq<uint8>): Tray {
    Tray(icon, "Stargazer", [Item("Write something down", Show().And(Tell("write"))), Command(DesktopRules.Quit)])
  }
}
