// Pages of all kinds, tried without a browser. The failures are in FailTests.dfy, and what needs a browser in BrowserTests.dfy.
module PageTests {
  import opened Plus.PageTest
  import opened Views = PageViews
  import Like = Plus.Like
  import S = Plus.Schema

  method {:site} Open() returns (site: Site) { site := PageOf(Views.All); }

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

  function {:scenario} KeepsStatesApart(): Scenario {
    Scenario("two of the same count for themselves")
      .Given(Visit("/two"))
      .When(Click("#right")).When(Click("#right")).When(Click("#left"))
      .Then(Shows("Clicked 1 times").Inside("#left")).Then(Shows("Clicked 2 times").Inside("#right"))
  }

  function {:scenario} ForgetsWhatIsGone(): Scenario {
    Scenario("what is not shown yet can get a value, and what is gone forgets it")
      .Given(Visit("/opens"))
      .When(Click("open")).Then(Shows("preset"))
      .When(Click("close")).Then(DoesNotShow("preset"))
      .When(Click("again")).Then(Shows("empty"))
  }

  function {:scenario} KeepsRows(): Scenario {
    Scenario("a row that is kept changes when its thing does").Given(Visit("/rows")).When(Tick("Sleep")).Then(IsTicked("Sleep")).Then(IsNotTicked("Buy milk"))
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
      .Given(Answers("/api/names", 200, "[1]"))
      .When(Click("Again"))
      .Then(Shows("No: the answer is not what was expected: [0] must be a string"))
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

  function {:scenario} RunsAScript(): Scenario {
    Scenario("JavaScript of the page answers and refuses")
      .Given(Visit("/script"))
      .When(Click("Draw"))
      .Then(Complains("there is no script draw"))
      .Given(ScriptAnswers("draw", S.Ints(), 300))
      .When(Click("Draw"))
      .Then(Shows("300"))
      .Then(Ran("draw", [("[0]", Like.IsNumber(3))]))
      .Given(ScriptRefuses("draw", "no ink"))
      .When(Click("Draw"))
      .Then(Complains("no ink"))
      .Given(ScriptAnswers("draw", S.Ints(), 7))
      .When(Reload)
      .When(Click("Draw"))
      .Then(Shows("7"))
  }

  function {:scenario} AScriptThatGoesOn(): Scenario {
    Scenario("JavaScript of the page takes its time")
      .Given(ScriptWaits("draw"))
      .Given(Visit("/script"))
      .When(Click("Draw"))
      .Then(Ran("draw"))
      .Then(Shows("0"))
      .When(ScriptAnswers("draw", S.Ints(), 300))
      .Then(Shows("300"))
      .Given(ScriptWaits("draw"))
      .When(Click("Draw"))
      .Then(Shows("300"))
      .When(ScriptRefuses("draw", "no ink"))
      .Then(Complains("no ink"))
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

  function {:scenario} SaysWhatWentWrong(): Scenario {
    Scenario("a page says that something went wrong, or does not")
      .Given(Visit("/removes")).Given(AnswersTo("DELETE", "/x", 404))
      .When(Click("Remove")).Then(Shows("the server answered 404"))
      .When(Click("Remove quietly")).Then(Complains("the server answered 404"))
  }

  // ---------------------------------------------------------------- time, addresses, what is saved

  function {:scenario} Ticks(): Scenario {
    Scenario("a clock ticks until it is stopped")
      .Given(Visit("/clock")).When(TimePasses(3500)).Then(Shows("3")).When(TimePasses(500)).Then(Shows("4"))
      .When(Click("Stop")).When(TimePasses(5000)).Then(Shows("4"))
  }

  function {:scenario} {:cases [("2026-12-30", "2026-12-30T00:00:00"), ("2026-12-30T08:30:00Z", "2026-12-30T08:30:00")]} KnowsTheDay(time: string, shown: string): Scenario {
    Scenario("the page has the time that the test says").Given(ItIs(time)).Given(Visit("/day")).Then(Shows(shown + "Z"))
  }

  function {:scenario} HearsAll(): Scenario {
    Scenario("a timer and an event of the same name, and two that hear it")
      .Given(Visit("/beats")).When(TimePasses(350)).When(Hears("x")).Then(Shows("3 1 2"))
  }

  function {:scenario} HearsTheWindow(): Scenario {
    Scenario("the window goes offline").Given(Visit("/clock")).When(Hears("offline")).Then(Shows("There is no network"))
  }

  function {:scenario} ClosesAMenu(): Scenario {
    Scenario("a menu stays open at a click in it, and closes at its button, at an item and elsewhere").Given(Visit("/more"))
      .When(Click("More")).Then(Count("menu", 1)).When(Click("What else?")).Then(Count("menu", 1)).When(Click("More")).Then(Count("menu", 0))
      .When(Click("More")).When(Click("Delete")).Then(Count("menu", 0)).When(Click("More")).When(Hears("click")).Then(Count("menu", 0))
      .When(Click("More")).Then(Count("menu", 1))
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
