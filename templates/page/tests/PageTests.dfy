// What somebody sees and does. `dafny-plus test` tries it without a browser, and `dafny-plus test --browser chromium` in one.
module TodoTests {
  import opened Plus.PageTest
  import opened TodoModel
  import opened TodoPage
  import Plus.Ui

  method {:site} Open() returns (site: Site) { site := PageOf(App); }

  function Added(text: string): Step { Steps([Type("What is to do?", text), Click("Add")]) }

  function {:scenario} TicksOff(): Scenario {
    Scenario("ticking lowers the count")
      .Given(Added("Water the plants"))
      .Given(Added("Call Ana"))
      .Then(Shows("2 of 2 left"))
      .When(Click("Water the plants"))
      .Then(IsTicked("Water the plants"))
      .Then(Shows("1 of 2 left"))
      .When(Click("Clear what is done"))
      .Then(DoesNotShow("Water the plants"))
      .Then(Shows("1 of 1 left"))
  }

  function {:scenario} Remembers(): Scenario {
    Scenario("the list is still there tomorrow").Given(Added("Call Ana")).When(Reload).Then(Shows("Call Ana")).Then(HasValue("What is to do?", ""))
  }

  // What the page says can be proved as well: when it says that all is done, nothing is left to do.
  lemma AllDoneIsTrue(things: Ui.State<seq<Thing>>)
    requires Rest(things).node.children[0] == Ui.Span("All done").node
    ensures forall thing <- things.value :: thing.done
  {
  }
}
