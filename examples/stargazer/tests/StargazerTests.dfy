module StargazerTests {
  import opened LogModel
  import opened Plus.Http.Message
  import opened Std.Wrappers
  import opened Plus.Desktop
  import Desk
  import Plus.Json
  import Plus.Utf8
  import Log
  import Plus.Sqlite
  import Plus.Text
  import Plus.Web

  method {:test} TextFilesAreObservations() {
    expect Desk.FromText("  Ring around the moon \nWide and pale.\nRain?\n", 365, 95)
        == Some(NewObservation("Ring around the moon", "Wide and pale.\nRain?", 5, 90));
    expect Desk.FromText("Two satellites", 0, 45) == Some(NewObservation("Two satellites", "", 0, 45));
    expect Desk.FromText(" \n ", 0, 45) == None;
    var long := Desk.FromText(Text.Repeat('a', 100) + "\n" + Text.Repeat('b', 3000), 0, 45);
    expect long.Some? && |long.value.name| == 80 && |long.value.note| == 2000;
  }

  // The user chooses two files, looks to the west, and the logbook takes what is right.
  function Files(question: Question): Returned {
    match question
    case AskChoice(_, _, _, _, _) => IsPaths(["/a.txt", "/b.txt"])
    case AskPage(_) => IsJson(Json.Array([Json.Number(270, 0), Json.Number(20, 0)]))
    case AskToRead(path) => IsBytes(Utf8.Encode(if path == "/a.txt" then "Mars\nRed." else " "))
    case AskSite(request) => IsResponse(JsonResponse(201, Json.Object([("id", Json.Number(1, 0)), ("name", Json.String("Mars")), ("note", Json.String("Red.")),
        ("azimuth", Json.Number(270, 0)), ("altitude", Json.Number(20, 0)), ("seen", Json.String("2026-12-30T07:00:00Z"))])))
    case _ => IsNothing
  }

  method {:test} ImportsFiles() {
    var played := Play(Desk.ImportFiles(), Files);
    expect played.end == Failure("b.txt has no name in its first line. The files before it were added."), if played.end.Failure? then played.end.error else "";
    var sent := seq(|played.asked|, i requires 0 <= i < |played.asked| => if played.asked[i].AskSite? then played.asked[i].request.BodyText().GetOr("") else "");
    expect "{\"name\":\"Mars\",\"note\":\"Red.\",\"azimuth\":270,\"altitude\":20}" in sent;
    expect played.asked[|played.asked| - 1].AskToTell?;
    var nobody := Play(Desk.ImportFiles(), (_: Question) => IsPaths([]));
    expect nobody.end == Success(0) && |nobody.asked| == 1;
  }

  method {:test} TheLogbook()
    decreases *
  {
    var db :- expect Sqlite.OpenMemory();
    var site :- expect Web.NewSite(Log.LogApp, Some(db));
    var empty := site.Ask(GET, "/observations");
    expect empty.status == 200 && empty.text == "[]\n", empty.text;
    var added := site.Ask(POST, "/observations", "{\"name\":\"Mars\",\"note\":\"\",\"azimuth\":200,\"altitude\":30}");
    expect added.status == 201;
    var ground := site.Ask(POST, "/observations", "{\"name\":\"Mars\",\"note\":\"\",\"azimuth\":200,\"altitude\":91}");
    expect ground.status == 422;
    var removed := site.Ask(DELETE, "/observations/1");
    expect removed.status == 204;
    var gone := site.Ask(GET, "/observations/1");
    expect gone.status == 404;
    db.Close();
  }
}
