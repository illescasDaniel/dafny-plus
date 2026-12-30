module TodoTests {
  import opened Plus.Ui
  import opened Plus.UiTest
  import opened TodoModel
  import opened TodoPage

  // A test does what a user does, and needs no browser.
  method {:test} AddsAndClears() decreases * {
    var screen := new Screen(App);
    screen.Type("What is to do?", "Water the plants");
    screen.Click("Add");
    screen.Type("What is to do?", "Call Ana");
    screen.Click("Add");
    var isThere := screen.Shows("2 of 2 left");
    expect isThere;
    screen.Click("Water the plants");
    isThere := screen.Shows("1 of 2 left");
    expect isThere;
    screen.Click("Clear what is done");
    isThere := screen.Shows("Water the plants");
    expect !isThere;
    isThere := screen.Shows("1 of 1 left");
    expect isThere;
  }

  // What the page says can be proved as well: when it says that all is done, nothing is left to do.
  lemma AllDoneIsTrue(things: State<seq<Thing>>)
    requires Rest(things).node.children[0] == Span("All done").node
    ensures forall thing <- things.value :: thing.done
  {
  }
}
