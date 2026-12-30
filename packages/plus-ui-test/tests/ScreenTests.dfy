// What the scenarios have no words for: the HTML of a page, the focus, and an answer that comes too late.
module ScreenTests {
  import opened Std.Wrappers
  import opened Plus.PageScreen
  import opened Plus.PageStage
  import H = Plus.Html
  import Seen = Plus.Seen
  import Ui = Plus.Ui
  import Views = PageViews

  method Shown(path: string) returns (screen: Screen)
    ensures screen.Valid() && fresh(screen.Parts)
    decreases *
  {
    screen := new Screen(Views.All);
    var done := screen.Do(ToOpen(path));
    expect done.Success?;
  }

  method Click(screen: Screen, what: string)
    requires screen.Valid()
    modifies screen.Parts
    ensures screen.Valid() && fresh(screen.Parts - old(screen.Parts))
    decreases *
  {
    var it := Seen.Find(SeenOf(screen.page.shown), Seen.What(what));
    expect it.Success?, it.error;
    var done := screen.Do(ToClick(it.value));
    expect done.Success?, done.error;
  }

  method {:test} WritesHtml()
    decreases *
  {
    var rows := Shown("/rows");
    Click(rows, "Sleep");
    var html := H.Render(rows.page.shown);
    expect html == "<ul><li class=\"row open\"><label>Buy milk<input type=\"checkbox\"></label></li><li class=\"row done\"><label>Sleep<input type=\"checkbox\" checked></label></li></ul>", html;
    var keys := Shown("/keys");
    html := H.Render(keys.page.shown);
    expect html == "<input value=\"\" id=\"field\">", html;
  }

  method {:test} MovesTheFocus()
    decreases *
  {
    var screen := Shown("/looks");
    Click(screen, "To the second");
    expect screen.browser.focused == "second";
  }

  // The old names stay until there are new ones, and an answer that comes too late does not count.
  method {:test} ForgetsLateAnswers()
    decreases *
  {
    var screen := Shown("/names");
    var done := screen.Do(ToAnswer("", "/api/names", Some(Reply(200, "[\"Ana\"]"))));
    done := screen.Do(ToAnswer("", "/api/names", None));
    Click(screen, "Again");
    Click(screen, "Again");
    expect H.Words(screen.page.shown) == "Ana Again Send", H.Words(screen.page.shown);
    expect |screen.browser.asked| == 2;
    var late := screen.browser.asked[0].0;
    screen.browser.asked := screen.browser.asked[1..];
    done := screen.Do(ToAnswer("", "/api/names", Some(Reply(200, "[\"Cleo\"]"))));
    screen.page.Answered(late, Ui.IsAnswer(Ui.Answer(200, "[\"Late\"]")));
    screen.Go();
    expect H.Words(screen.page.shown) == "Cleo Again Send", H.Words(screen.page.shown);
  }
}
