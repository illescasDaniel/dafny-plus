// Pages of all kinds, tried without a browser. The failures are in FailTests.dfy, and what needs a browser in BrowserTests.dfy.
module PageTests {
  import opened Plus.PageTest
  import opened Views = PageViews
  import Like = Plus.Like
  import S = Plus.Schema

  method {:site} Open() returns (site: Site) { site := WithoutBrowser(Views.All); }

  function {:scenario} Counts(): Scenario {
    Scenario("a counter counts")
      .Given(Visit("/counter"))
      .Then(Shows("Clicked 0 times"))
      .When(Click("Clicked 0 times"))
      .When(Click("Clicked 1 times"))
      .Then(Has("Clicked 2 times").Role("button"))
      .Then(DoesNotShow("Clicked 1 times"))
  }

  function Added(text: string): Step { Steps([Type("What to do", text), Click("Add")]) }

  function {:scenario} FillsInAForm(): Scenario {
    Scenario("things are added and ticked off")
      .Given(Visit("/todos"))
      .Then(IsOff("Add"))
      .Given(Type("What to do", "Buy milk"))
      .Then(HasValue("What to do", "Buy milk"))
      .Then(IsOn("Add"))
      .When(Click("Add"))
      .Then(HasValue("What to do", ""))
      .When(Steps([Type("What to do", "Sleep"), Press("What to do", "Enter")]))
      .Then(Count("listitem", 2))
      .Then(Shows("2 of 2 left"))
      .When(Click("Buy milk"))
      .Then(IsTicked("Buy milk"))
      .Then(IsNotTicked("Sleep"))
      .Then(Shows("1 of 2 left"))
      .When(Untick("Buy milk"))
      .When(Tick("Sleep"))
      .When(Tick("Sleep"))
      .Then(IsNotTicked("Buy milk"))
      .Then(IsTicked("Sleep"))
  }

  function {:scenario} FindsTheRightOne(): Scenario {
    Scenario("one of several is found by what is next to it")
      .Given(Visit("/todos"))
      .Given(Steps([Added("Buy milk"), Added("Sleep"), Added("Read")]))
      .When(Click("Remove").Inside("Sleep"))
      .Then(DoesNotShow("Sleep"))
      .Then(Shows("Buy milk"))
      .Then(Count("button", 1).Inside("Read"))
      .Then(Shows("Remove").Inside("Buy milk"))
  }

  function {:scenario} {:cases [("Small", "s"), ("Large", "l"), ("l", "l")]} Chooses(option: string, value: string): Scenario {
    Scenario("an option is chosen by its words or its value").Given(Visit("/size")).When(Choose("Size", option)).Then(HasValue("Size", value)).Then(Shows("It is " + value))
  }

  function {:scenario} HearsKeys(): Scenario {
    Scenario("keys are heard, each by its own")
      .Given(Visit("/keys")).When(Press("#field", "Enter")).When(Press("#field", "Escape")).Then(HasValue("#field", "e!x"))
  }

  // ---------------------------------------------------------------- servers and programs

  function {:scenario} LoadsNames(): Scenario {
    Scenario("names come from a server")
      .Given(Visit("/names"))
      .Then(Shows("Please wait"))
      .When(AnswersWith("/api/names", S.ListOf(S.Strings()), ["Ana", "Ben"]))
      .Then(Shows("Ana")).Then(Shows("Ben")).Then(DoesNotShow("Please wait"))
      .Given(NoAnswer("/api/names"))
      .When(Click("Again"))
      .Then(Shows("Ana"))
      .When(Answers("/api/names", 503, "{\"detail\":\"we are closed\"}"))
      .Then(Shows("No: we are closed"))
      .Given(NoConnection("/api/names"))
      .When(Click("Again"))
      .Then(Shows("No: no connection"))
  }

  function {:scenario} SendsNames(): Scenario {
    Scenario("a name is sent, and nothing before")
      .Given(Answers("/api/names", 200, "[]"))
      .Given(AnswersTo("POST", "/api/names", 201, "\"Cleo\""))
      .Given(Visit("/names"))
      .Then(DidNotAsk("POST", "/api/names"))
      .When(Click("Send"))
      .Then(Asked("GET", "/api/names"))
      .Then(Asked("POST", "/api/names", [("name", Like.Is("Cleo")), ("age", Like.AnyNumber)]))
  }

  function {:scenario} CallsTheProgram(): Scenario {
    Scenario("the desktop program answers, and refuses")
      .Given(Visit("/program"))
      .Given(ProgramAnswers("double", S.Ints(), 42))
      .When(Click("Double"))
      .Then(Shows("42"))
      .Then(Called("double", [("", Like.IsNumber(21))]))
      .Given(ProgramRefuses("double", "too much"))
      .When(Click("Double"))
      .Then(Complains("too much"))
  }

  // ---------------------------------------------------------------- time, addresses, what is saved

  function {:scenario} Ticks(): Scenario {
    Scenario("a clock ticks until it is stopped")
      .Given(Visit("/clock")).When(TimePasses(3500)).Then(Shows("3")).When(TimePasses(500)).Then(Shows("4"))
      .When(Click("Stop")).When(TimePasses(5000)).Then(Shows("4"))
  }

  function {:scenario} HearsTheWindow(): Scenario {
    Scenario("the window goes offline").Given(Visit("/clock")).When(Hears("offline")).Then(Shows("There is no network"))
  }

  function {:scenario} GoesBack(): Scenario {
    Scenario("links, back, forward and a new load")
      .Given(Visit("/"))
      .When(Click("Counter")).Then(IsAt("/counter"))
      .When(Click("Clicked 0 times")).Then(Shows("Clicked 1 times"))
      .When(Back).Then(IsAt("/")).Then(DoesNotShow("Clicked 1 times"))
      .When(Forward).Then(IsAt("/counter"))
      .When(Click("Clicked 0 times"))
      .When(Reload).Then(IsAt("/counter")).Then(Shows("Clicked 0 times"))
  }

  function {:scenario} Remembers(): Scenario {
    Scenario("a name is still there after a new load")
      .Given(Saved("name", S.Strings(), "Ana"))
      .Given(Visit("/hello")).Then(Shows("Hello Ana!"))
      .When(Type("Your name", "Ben")).When(Reload).Then(Shows("Hello Ben!"))
  }
}
