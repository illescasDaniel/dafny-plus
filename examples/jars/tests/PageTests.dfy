// The page without its program: the tests say what that answers. Without a browser, or with `dafny-plus test --browser chromium` in one.
module JarsPageTests {
  import opened Plus.PageTest
  import opened JarsModel
  import opened JarsModelDerived
  import Like = Plus.Like
  import JarsPage

  method {:site} Open() returns (site: Site) { site := PageOf(JarsPage.App); }

  function Holding(entries: seq<Entry>): Step { ProgramAnswers("open", BookSchema(), Book(entries, Fresh.fills)) }
  // In March, with two things taken out already.
  const Opened := Steps([ItIs("2026-03-09"), Holding([Entry(1, "2026-03-02", Food, 1250, "Bread"), Entry(2, "2026-03-05", Travel, 2000, "Train")])])
  function TakenOut(what: string, amount: string): Step { Steps([Type("What for?", what), Type("Amount", amount), Click("Take out of Food")]) }

  function {:scenario} ShowsTheMonth(): Scenario {
    Scenario("the jars of this month, and what was taken out")
      .Given(Opened)
      .Then(Shows("March 2026"))
      .Then(Shows("1317.50 left of 1350.00"))
      .Then(Has("Food 387.50").Role("button"))
      .Then(Count("listitem", 2))
      .When(Click("The month before"))
      .Then(Shows("February 2026"))
      .Then(Shows("Nothing taken out yet."))
  }

  function {:scenario} TakesOutOfAJar(): Scenario {
    Scenario("something is taken out of a jar")
      .Given(Opened)
      .Given(Click("Food 387.50"))
      .Then(DoesNotShow("Train"))
      .When(TakenOut("Cheese", "4,20"))
      .Then(Called("add", [("day", Like.Is("2026-03-09")), ("jar", Like.Is("food")), ("cents", Like.IsNumber(420)), ("what", Like.Is("Cheese"))]))
  }

  function {:scenario} {:cases ["many", "0", "-3", "1.234"]} RefusesAmounts(amount: string): Scenario {
    Scenario("what is no amount").Given(Opened).Given(Click("Food 387.50")).When(TakenOut("Cheese", amount)).Then(Shows("The amount is a number such as 12.50."))
  }

  function {:scenario} KeepsWhatWasTyped(): Scenario {
    Scenario("what was typed is still there when the program refuses, and gone when it is done")
      .Given(Opened)
      .Given(ProgramRefuses("add", "the disk is full"))
      .Given(Click("Food 387.50"))
      .When(TakenOut("Cheese", "4.20"))
      .Then(Shows("the disk is full"))
      .Then(HasValue("What for?", "Cheese"))
      .Given(ProgramAnswers("add", BookSchema(), Fresh))
      .When(Click("Take out of Food"))
      .Then(HasValue("What for?", ""))
      .Then(DoesNotShow("the disk is full"))
  }

  function {:scenario} SaysWhyItCannotOpen(): Scenario {
    Scenario("the file is broken").Given(ProgramRefuses("open", "jars.json is broken")).Then(Shows("jars.json is broken")).Then(Has("Try again"))
  }

  function {:scenario} IsReadyToType(): Scenario {
    Scenario("a chosen jar waits for words").OnlyInBrowser().Given(Opened).When(Click("Food 387.50")).Then(HasFocus("What for?"))
  }
}
