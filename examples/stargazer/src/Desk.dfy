// What a page cannot do and a program can: dialogs, files, more windows. In front of the logbook.
module Desk {
  import opened LogModel
  import opened LogModelDerived
  import opened Plus.Http.Message
  import opened Std.BoundedInts
  import opened Std.Wrappers
  import Plus.Desktop
  import Plus.Files
  import Plus.Format
  import Plus.Http.Handling
  import Plus.Json
  import Plus.Path
  import Plus.Text
  import Plus.Schema
  import Plus.Web

  // A text file is an observation: its first line is the name. Where it was seen is not in it, so that is where the user looks.
  function FromText(text: string, azimuth: nat, altitude: nat): Option<NewObservation>
  {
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

  function Said(name: string, value: Json.Json): Response { JsonResponse(200, Json.Object([(name, value)])) }

  // The page shows `detail`, as for the errors of Plus.Web.
  function Wrong(status: nat, detail: string): Response { JsonResponse(status, Json.Object([("detail", Json.String(detail))])) }

  class Handler extends Handling.Handler {
    const window: Desktop.Window
    const site: Web.Site
    const next: Handling.Handler      // the files of the page, and then the site

    constructor (window: Desktop.Window, site: Web.Site, next: Handling.Handler) {
      this.window, this.site, this.next := window, site, next;
    }

    method Handle(request: Request) returns (response: Response)
      decreases *
    {
      match (request.verb, request.path) {
        case (POST, "/desk/import") => response := Import();
        case (POST, "/desk/picture") => response := SavePicture(request.body);
        case (POST, "/desk/open") => response := OpenWindow(request.query);
        case (POST, "/desk/full") => window.Reshape(Desktop.Fullscreen); return EmptyResponse(204);
        case (POST, "/desk/normal") => window.Reshape(Desktop.Normal); return EmptyResponse(204);
        case (GET, "/desk/graphics") => response := WhoDraws();
        case _ =>
          response := next.Handle(request);
          // From whatever window it came: the logbook on the screen is the one in the database.
          if request.verb !in [GET, HEAD] && response.status < 300 { Changed(); }
      }
    }

    method Changed()
      decreases *
    {
      window.Tell("changed");
      var all := site.Ask(GET, "/observations");
      match Json.Parse(all.text) {
        case Success(Array(items)) =>
          window.SetTitle(if items == [] then "Stargazer" else "Stargazer (" + Format.Nat(|items|) + ")");
        case _ =>
      }
    }

    method Import() returns (response: Response)
      decreases *
    {
      var chosen := window.ChooseFiles("Import observations", filters := [Desktop.Filter("Text", ["txt", "md"])]);
      if chosen.Failure? { return Wrong(500, Desktop.Describe(chosen.error)); }
      if chosen.value == [] { return Said("added", Json.Number(0, 0)); }
      // The page knows where the user looks.
      var looking := window.Evaluate("sky.looking()");
      var azimuth, altitude := 0, 45;
      match looking {
        case Success(Array(two)) =>
          if |two| == 2 && two[0].Number? && two[1].Number? && two[0].mantissa >= 0 && two[1].mantissa >= 0 && two[0].exponent == two[1].exponent == 0 {
            azimuth, altitude := two[0].mantissa, two[1].mantissa;
          }
        case _ =>
      }
      var added := 0;
      for i := 0 to |chosen.value| {
        var text := Files.ReadText(chosen.value[i]);
        var it := if text.Success? then FromText(text.value, azimuth + 8 * i, altitude) else None;
        if it.None? {
          Changed();
          return Wrong(422, Path.FileName(chosen.value[i]) + " is not a text with a name in its first line. " + Format.Nat(added) + " were added before it.");
        }
        var answer := site.Ask(POST, "/observations", Schema.ToText(NewObservationSchema(), it.value));
        if answer.status != 201 {
          Changed();
          return Wrong(500, "The logbook did not take " + Path.FileName(chosen.value[i]) + ". " + Format.Nat(added) + " were added before it.");
        }
        added := added + 1;
      }
      Changed();
      return Said("added", Json.Number(added, 0));
    }

    method SavePicture(picture: seq<uint8>) returns (response: Response) {
      var chosen := window.ChooseNewFile("sky.png", "Save the picture", filters := [Desktop.Filter("PNG picture", ["png"])]);
      if chosen.Failure? { return Wrong(500, Desktop.Describe(chosen.error)); }
      if chosen.value.None? { return Said("path", Json.Null); }
      var written := Files.WriteBytes(chosen.value.value, picture);
      if written.Failure? { return Wrong(500, "The picture could not be written to " + chosen.value.value + "."); }
      return Said("path", Json.String(chosen.value.value));
    }

    // Answers when that window is closed: each request has a thread of its own.
    method OpenWindow(id: string) returns (response: Response)
      decreases *
    {
      var other := Desktop.New(Desktop.Options("Observation", width := 420, height := 360, data := "stargazer"));
      var ended := other.Run(Desktop.Served(this, "/one.html?" + id));
      return if ended.Success? then EmptyResponse(204) else Wrong(500, Desktop.Describe(ended.error));
    }

    method WhoDraws() returns (response: Response) {
      var graphics := window.Graphics();
      if graphics.Failure? { return Wrong(500, Desktop.Describe(graphics.error)); }
      return JsonResponse(200, Json.Object([("webgl", Json.String(graphics.value.webgl)), ("webgpu", Json.String(graphics.value.webgpu)),
                                            ("software", Json.Bool(graphics.value.IsSoftware()))]));
    }
  }
}
