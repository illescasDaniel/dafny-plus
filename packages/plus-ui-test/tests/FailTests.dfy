// What scenarios say when something is wrong.
module FailTests {
  import opened Std.Wrappers
  import opened Plus.PageTest
  import Run = Plus.PageTestRun
  import S = Plus.Schema
  import Text = Plus.Text
  import Views = PageViews

  method Says(scenario: Scenario, problem: string)
    decreases *
  {
    SaysAt(WithoutBrowser(Views.All), scenario, problem);
  }

  method SaysAt(site: Site, scenario: Scenario, problem: string)
    decreases *
  {
    var done := Run.Try(site, scenario);
    expect done.Failure?, scenario.title + " went well";
    var all := Text.Join(done.error.problems, "; ");
    expect Text.Contains(all, problem), all;
  }

  method {:test} SaysWhatIsWrong()
    decreases *
  {
    Says(Scenario("1").When(Click("Nothing")), "there is no \"Nothing\". There is: heading \"Pages\", link \"Counter\", link \"Clock\"");
    var two := Scenario("2").Given(Visit("/todos")).Given(Steps([Type("What to do", "a"), Click("Add"), Type("What to do", "b"), Click("Add")]));
    Says(two.When(Click("Remove")), "there are 2 of \"Remove\": button \"Remove\" in listitem \"a Remove\"; button \"Remove\" in listitem \"b Remove\". Say which one with .Inside");
    Says(two.When(Click("Remove").Inside("c")), "there is no \"Remove\" inside \"c\", because there is no \"c\"");
    Says(two.When(Click("Add")), "button \"Add\" is off");
    Says(two.When(Type("Add", "x")), "button \"Add\" is off");
    Says(two.When(Type("Remove", "x").Inside("a")), "takes no letters");
    Says(two.When(Tick("What to do")), "textbox \"What to do\" is nothing to tick");
    Says(two.When(Press("Remove", "Escape").Inside("a")), "nothing happens then: nobody listens to the keys there");
    Says(two.Then(Count("listitem", 3)), "there are 2");
    Says(two.Then(Shows("of 2 lef")), "it is not there");
    Says(two.Then(DoesNotShow("2 of 2")), "it is there");
    Says(two.Then(IsTicked("a")), "it is not ticked");
    Says(two.Then(HasValue("What to do", "x")), "it is \"\"");
    Says(Scenario("3").Given(Visit("/size")).When(Choose("Size", "Huge")), "there is no option \"Huge\", but \"Small\", \"Middle\", \"Large\"");
    Says(Scenario("4").When(Click("Pages")), "nothing happens then");
    Says(Scenario("5").When(Back).Then(Shows("Pages")), "there is no page to go back to");
    Says(Scenario("6").Then(IsAt("/x")), "it is /");
    Says(Scenario("7").Given(Visit("/counter")), Run.Unsaid);
    Says(Scenario("7").Then(Shows("Pages")).When(Click("Counter")), Run.Unsaid);
    Says(Scenario("7"), Run.Unsaid);
    Says(Scenario("8").When(Visit("x")), "begins with /");
    Says(Scenario("9").When(Press("Counter", "x")), "for letters there is Type");
    Says(Scenario("10").Then(Shows("Pages")).Given(Saved("name", S.Strings(), "x")), "the page is open already");
    Says(Scenario("10").Then(Shows("Pages")).Given(ItIs("2026-12-30")), "the page is open already");
    Says(Scenario("10").Given(ItIs("tomorrow")), "is no time");
    Says(Scenario("11").When(Hears("offline")), "the page does not listen to offline");
    Says(Scenario("12").When(Visit("/names")).Then(Asked("POST", "/api/names")), "it did not. It asked for GET /api/names");
    Says(Scenario("13").Given(ProgramRefuses("double", "no")).Given(Visit("/program")).When(Click("Double")).Then(Shows("0")),
         "the page does not handle that this went wrong: no");
    Says(Scenario("14").When(Back.Inside("x")), "Inside is for a step with something on the page");
    Says(Scenario("15").Then(Shows("Pages").Role("button")), "Role is for a check of something on the page");
  }

  // The same in a browser, when there is one: scripts/page-live.sh.
  method {:test} RefusesInBoth()
    decreases *
  {
    var site := PageOf(Views.All);
    for i := 0 to 2 {
      SaysAt(site, Scenario("1").Given(Visit("/person")).When(Untick("Large")), "radio \"Large\" cannot be unticked");
      SaysAt(site, Scenario("2").Given(Visit("/events")).When(Type("#c", "x")), "is there to read only");
      SaysAt(site, Scenario("3").Given(Visit("/person")).When(Type("Age", "old")), "takes only a number");
      SaysAt(site, Scenario("4").Given(Visit("/counter")).When(Back).Then(Shows("Clicked")), "there is no page to go back to");
      SaysAt(site, Scenario("5").Given(Visit("/events")).When(Leave("#a")).Then(Shows("next")), "nobody is in it");
      SaysAt(site, Scenario("7").Given(Visit("/events")).When(Tick("box")), if site.OnScreen? then "it does not stay so" else "did not change its state");
      SaysAt(site, Scenario("6").Given(Visit("/events")).When(Press("#log", "Enter")), "cannot get the keys");
      if site.OnScreen? { return; }
      site := WithoutBrowser(Views.All);
    }
  }

  // Never silently left out.
  method {:test} RefusesWhatNeedsABrowser()
    decreases *
  {
    Says(Scenario("1").Then(IsVisible("Pages")), "needs a browser: try it with dafny-plus test --browser chromium");
    Says(Scenario("2").Then(HasFocus("Pages")), "needs a browser");
    Says(Scenario("3").When(PointAt("Pages")), "needs a browser");
    Says(Scenario("4").When(Press("Counter", "Control+a")), "need a browser");
    Says(Scenario("6").Given(WindowIs(360, 620)), "this needs a browser: try it with dafny-plus test --browser chromium");
    Says(Scenario("7").Given(PrefersDark), "this needs a browser");
    Says(Scenario("8").Given(PrefersLight), "this needs a browser");
    Says(Scenario("9").Given(InTimeZone("Pacific/Auckland")), "this needs a browser");
    Says(Scenario("10").Then(HasStyle("Pages", "color", "rgb(0, 0, 0)")), "this needs a browser");
    var done := Run.Try(WithoutBrowser(Views.All), Scenario("5").OnlyInBrowser().Then(IsVisible("Pages")));
    expect done == Success(["5: not tried, it needs a browser: dafny-plus test --browser chromium"]);
  }

  // Only when there is one.
  method {:test} SaysWhatIsWrongInABrowser()
    decreases *
  {
    var site := PageOf(Views.All);
    if site.OnScreen? { return; }
    var looks := Scenario("1").Given(Visit("/looks"));
    SaysAt(site, looks.Then(HasStyle("#around", "color", "red")), "it is \"rgb(1, 2, 3)\"");
    SaysAt(site, looks.Then(HasStyle("#nowhere", "color", "red")), "there is no \"#nowhere\"");
    SaysAt(site, looks.Then(HasStyle("#around", "backgroundColor", "red")), "CSS has no property backgroundColor: write it as there, such as background-color");
    SaysAt(site, looks.Then(HasStyle("#around", "border", "1px solid rgb(0, 0, 0)")), "it has no value");
    SaysAt(site, looks.Then(HasStyle("#around", "--unknown", "1px")), "it has no value");
    SaysAt(site, looks.Given(InTimeZone("Pacific/Auckland")), "the page is open already: say this before");
    SaysAt(site, Scenario("2").Given(InTimeZone("Pacific/Aukland")).Then(Shows("Pages")), "Invalid timezone ID: Pacific/Aukland");
  }

  method {:test} RefusesWhatCannotBe()
    decreases *
  {
    Says(Scenario("1").Given(WindowIs(0, 300)), "the window is 0 x 300, and can only have from 1 to 10000000 pixels in each direction");
    Says(Scenario("2").Given(WindowIs(300, 10_000_001)), "the window is 300 x 10000001, and can only");
    Says(Scenario("3").Given(InTimeZone("")), "a time zone has a name");
  }

  method {:test} KnowsAddresses() {
    expect OnAddress("localhost:8080").Nowhere?;
    expect OnAddress("http://localhost:8080/") == InBrowser("chromium", "", "http://localhost:8080");
  }
}
