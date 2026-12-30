// What needs a browser. Without one these are not tried, and the tests say so.
module BrowserTests {
  import opened Plus.PageTest
  import Views = PageViews

  method {:site} Open() returns (site: Site) { site := WithoutBrowser(Views.All); }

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
}
