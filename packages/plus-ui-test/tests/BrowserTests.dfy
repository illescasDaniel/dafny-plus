// What needs a browser. Without one these are not tried, and the tests say so.
module BrowserTests {
  import opened Std.Wrappers
  import opened Plus.PageStage
  import opened Plus.PageTest
  import See = Plus.Seen
  import Views = PageViews

  method {:site} Open() returns (site: Site) { site := PageOf(Views.All); }

  function {:scenario} KnowsWhatIsVisible(): Scenario {
    Scenario("what cannot be seen is not shown").OnlyInBrowser()
      .Given(Visit("/looks"))
      .Then(IsVisible("Always here"))
      .Then(IsHidden("#never"))
      .Then(DoesNotShow("Never here"))
      .Then(IsHidden("#help"))
  }

  function {:scenario} MovesTheFocus(): Scenario {
    Scenario("the focus goes where a click or the page puts it").OnlyInBrowser()
      .Given(Visit("/looks"))
      .When(Click("First")).Then(HasFocus("First"))
      .When(Press("First", "Tab")).Then(HasFocus("Second"))
      .When(Click("First")).When(Click("To the second")).Then(HasFocus("Second"))
  }

  function {:scenario} HasAMouse(): Scenario {
    Scenario("the mouse points at something").OnlyInBrowser().Given(Visit("/looks")).When(PointAt("Always here")).Then(Shows("Help"))
  }

  const InBlack := HasStyle("#around", "color", "rgb(1, 2, 3)")
  const IsNarrow := HasStyle("#around", "color", "rgb(4, 5, 6)")
  const IsDark := HasStyle("#around", "background-color", "rgb(7, 8, 9)")
  const IsLight := HasStyle("#around", "background-color", "rgba(0, 0, 0, 0)")

  function {:scenario} HasAWindow(): Scenario {
    Scenario("the window changes its size").OnlyInBrowser()
      .Given(Visit("/looks")).Then(InBlack)
      .When(WindowIs(360, 620)).Then(IsNarrow)
      .When(Reload).Then(IsNarrow)
      .When(WindowIs(601, 620)).Then(InBlack)
  }

  function {:scenario} FollowsTheSystem(): Scenario {
    Scenario("the system becomes dark and light again").OnlyInBrowser()
      .Given(Visit("/looks")).Then(IsLight)
      .When(PrefersDark).Then(IsDark)
      .When(Reload).Then(IsDark)
      .When(PrefersLight).Then(IsLight)
  }

  function {:scenario} BeginsNarrowAndDark(): Scenario {
    Scenario("the page opens in a narrow window of a dark system").OnlyInBrowser().Given(WindowIs(360, 620)).Given(PrefersDark).Given(Visit("/looks")).Then(IsNarrow).Then(IsDark)
  }

  function {:scenario} {:cases [("UTC", "2026-12-30"), ("Pacific/Auckland", "2026-12-31"), ("America/New_York", "2026-12-30")]} KnowsWhereItIs(zone: string, day: string): Scenario {
    Scenario("the day is that of the time zone").OnlyInBrowser().Given(InTimeZone(zone)).Given(ItIs("2026-12-30T12:30:00Z")).Given(Visit("/here")).Then(Shows(day))
  }

  // All that one check asks for, of each element.
  function {:scenario} TellsSeveralStyles(): Scenario {
    Scenario("a check of its own asks for several styles").OnlyInBrowser().Given(Visit("/looks")).Then(
      Check("has the borders 2px and 1px", Some(See.What("#around")), true, (look: Look, at: See.Path) =>
        var it := See.At(look.page, at);
        if it.Style("border-top-width") == Some("2px") && it.Style("border-left-width") == Some("1px") then [] else ["it has others"],
        ["border-top-width", "border-left-width"]))
  }
}
