module StargazerTests {
  import opened LogModel
  import opened Plus.Http.Message
  import opened Std.Wrappers
  import Desk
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
