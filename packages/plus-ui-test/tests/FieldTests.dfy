// What a browser does by itself with fields, forms and addresses. These run in one as well, and say the same there: scripts/page-live.sh.
module FieldTests {
  import opened Plus.PageTest
  import Views = PageViews
  import opened Plus.Ui

  method {:site} Open() returns (site: Site) { site := PageOf(Views.All); }

  // ---------------------------------------------------------------- forms

  function Filled(name: string, mail: string, age: string): Step { Steps([Visit("/person"), Type("Name", name), Type("Mail", mail), Type("Age", age), Tick("I am sure"), Tick("Large")]) }

  function {:scenario} {:cases [("", "", "", 0), ("Ana", "", "", 1), ("Ana", "ana", "", 0), ("Ana", "ana@x.org", "17", 0), ("Ana", "ana@x.org", "121", 0), ("Ana", "ana@-x.org", "18", 0),
                                ("Ana", "ana@x.org", "18", 1), ("Ana", "ana@x.org", "1.5", 0)]}
  LooksAtAForm(name: string, mail: string, age: string, times: nat): Scenario {
    Scenario("a form is sent when all its fields are right")
      .Given(Filled(name, mail, age))
      .When(Click("Save")).Then(Shows("Saved " + Str(times) + " times"))
      .When(Press("Mail", "Enter")).Then(Shows("Saved " + Str(2 * times) + " times"))
      .When(Click("Save as it is")).Then(Shows("Saved " + Str(2 * times + 1) + " times"))
  }

  function {:scenario} NeedsTicks(): Scenario {
    Scenario("boxes have to be ticked when they are needed, and one of the round ones")
      .Given(Visit("/person")).Given(Type("Name", "Ana"))
      .When(Click("Save")).Then(Shows("Saved 0 times"))
      .When(Click("I am sure")).When(Click("Save")).Then(Shows("Saved 0 times"))
      .When(Click("Small")).Then(IsTicked("Small"))
      .When(Click("Small")).Then(IsTicked("Small"))
      .When(Click("Save")).Then(Shows("Saved 1 times"))
      .When(Tick("Large")).Then(IsNotTicked("Small"))
      .When(Untick("I am sure")).When(Click("Save")).Then(Shows("Saved 1 times"))
  }

  function {:scenario} {:cases [("Alone", "1"), ("Box", "0"), ("First", "0"), ("Off", "0")]} SendsWithEnter(field: string, sent: string): Scenario {
    Scenario("Enter sends a form without a button when it has one field")
      .Given(Visit("/plain")).When(Click(field)).Then(Shows("Sent 0")).When(Press(field, "Enter")).Then(Shows("Sent " + sent))
  }

  // ---------------------------------------------------------------- what is heard

  function {:scenario} HearsInOrder(): Scenario {
    Scenario("a field tells of each letter, and of its end when somebody leaves it")
      .Given(Visit("/events"))
      .When(Type("#a", "x"))
      .Then(Shows("focus input:x"))
      .When(Click("next")).Then(Shows("focus input:x change:x blur next clicked"))
  }

  function {:scenario} ForgetsAFieldThatIsGone(): Scenario {
    Scenario("a field that is taken away tells nothing any more")
      .Given(Visit("/gone"))
      .When(Type("#field", "text")).When(Press("#field", "Escape")).Then(Shows("closed"))
      .When(Type("#three", "text")).When(Press("#three", "Delete")).Then(Count("listitem", 1))
      .When(Type("#two", "text")).Then(DoesNotShow("left")).When(Leave("#two")).Then(Shows("log: two=text left two"))
  }

  function {:scenario} {:cases ["one", "two", "three"]} KeepsAFieldThatMoves(row: string): Scenario {
    Scenario("a field that moves keeps its text, and nobody has left it")
      .Given(Visit("/gone"))
      .When(Type("#" + row, "text")).When(Press("#" + row, "Escape")).Then(DoesNotShow("left"))
      .When(Leave("#" + row)).Then(Shows("log: " + row + "=text left " + row))
  }

  function {:scenario} WritesAddresses(): Scenario {
    var far := "/gone?q=a%20b%C3%A9%27&%3C|{}%3E#c%20d'{";
    Scenario("an address is the same at once, after going back and forward, and when it is loaded again")
      .Given(Visit("/gone"))
      .When(Click("Far")).Then(IsAt(far)).Then(Shows(far))
      .When(Click("Far")).When(Click("Near")).Then(IsAt("/gone")).Then(DoesNotShow("/gone?")).When(Back).Then(Shows(far))
      .When(Reload).Then(Shows(far))
      .When(Back).Then(IsAt("/gone")).Then(DoesNotShow(far))
  }

  function {:scenario} EndsWithEnter(): Scenario {
    Scenario("Enter ends what is written, once")
      .Given(Visit("/events"))
      .When(Type("#a", "x")).When(Press("#a", "Enter")).When(Press("#a", "Enter")).When(Leave("#a"))
      .Then(Shows("focus input:x key:Enter change:x key:Enter blur"))
  }

  function {:scenario} TellsNothingNew(): Scenario {
    Scenario("what is as it was before is no change").Given(Visit("/events")).When(Type("#a", "")).When(Leave("#a")).Then(Shows("blur")).Then(DoesNotShow("input:")).Then(DoesNotShow("change:"))
  }

  function {:scenario} HearsWhenItIsDone(): Scenario {
    Scenario("a field that only hears of changes keeps what is written until then")
      .Given(Visit("/events"))
      .When(Type("#b", "x")).Then(HasValue("#b", "x")).Then(DoesNotShow("x!"))
      .When(Leave("#b")).Then(HasValue("#b", "x!")).Then(Shows("x!"))
      .When(Type("#b", "y")).When(Click("next")).Then(HasValue("#b", "y!"))
  }

  function {:scenario} ClicksOnWords(): Scenario {
    Scenario("a click on the words of a box ticks it, and it tells of that")
      .Given(Visit("/events")).When(Click("box")).Then(Shows("click on")).Then(IsNotTicked("box"))
      .When(Press("box", " ")).Then(Shows("click on key: click on"))
  }

  function {:scenario} HearsWhatIsShown(): Scenario {
    Scenario("OnShow is for each that comes into the page, once")
      .Given(Visit("/shown")).Then(Shows("Seen 1"))
      .When(Click("More")).Then(Shows("Seen 2")).When(Click("More")).Then(Shows("Seen 2")).When(Click("More")).Then(Shows("Seen 3"))
  }

  // ---------------------------------------------------------------- time and addresses

  function {:scenario} ChangesItsPace(): Scenario {
    Scenario("a timer with another pause begins again")
      .Given(Visit("/pace")).When(TimePasses(1500)).Then(Shows("At 1"))
      .When(Click("Faster")).When(TimePasses(250)).Then(Shows("At 3"))
  }

  function {:scenario} WaitsForLong(): Scenario {
    Scenario("two hours pass").Given(Visit("/clock")).When(TimePasses(7_200_000)).Then(Shows("7200"))
  }

  function {:scenario} LoadsAgain(): Scenario {
    Scenario("back to a page that was left is a new load, and within a page it is not")
      .Given(Visit("/counter")).When(Click("Clicked 0 times"))
      .When(Visit("/")).When(Back).Then(IsAt("/counter")).Then(Shows("Clicked 0 times"))
      .When(Forward).Then(IsAt("/")).When(Click("Counter")).When(Click("Clicked 0 times"))
      .When(Back).When(Forward).Then(Shows("Clicked 0 times"))
  }

  function {:scenario} OpensAPlace(): Scenario {
    Scenario("another place of the page, when somebody opens it, is a new load")
      .Given(Visit("/counter")).When(Click("Clicked 0 times"))
      .When(Visit("/counter#below")).Then(IsAt("/counter#below")).Then(Shows("Clicked 0 times"))
      .When(Click("Clicked 0 times")).When(Back).Then(IsAt("/counter")).Then(Shows("Clicked 1 times"))
  }

  function {:scenario} AsksFromWhereItIs(): Scenario {
    Scenario("an address without a / at the beginning is found from that of the page")
      .Given(Answers("/api/names", 200, "[\"Ana\"]"))
      .Given(Visit("/deep/names")).Then(Shows("There are 1")).Then(Asked("GET", "/api/names"))
      .When(Click("Up")).Then(IsAt("/counter?x=../y")).Then(Has("Clicked 0 times"))
  }
}
