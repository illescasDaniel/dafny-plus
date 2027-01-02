// What tries the scenarios of Plus.PageTest. The methods that derive writes call Holds.
module Plus.PageTestRun {
  import opened Std.Wrappers
  import opened PageStage
  import opened PageTest
  import opened Report = TestReport
  import Clock
  import PageBrowser
  import PageRules
  import PageScreen
  import Seen
  import Text

  // Such a test would look like one that passed.
  const Unsaid := "it does not say what is true at the end: add a Then"

  // How long something may take to become true in a browser, in milliseconds.
  const Patience := 5_000

  // What happened. `isOpen`: somebody looked at the page. `known`: the problems that a check named.
  datatype Story = Story(isOpen: bool := false, log: seq<string> := [], known: seq<string> := [])

  // Tries it in a page of its own. What there is to know about it when nothing is wrong.
  method Try(site: Site, scenario: Scenario) returns (r: Result<seq<string>, Wrong>)
    decreases *
  {
    var stage: Stage;
    match site {
      case Nowhere(why) => return Failure(Wrong([], [why]));
      case OnScreen(view) =>
        if scenario.isForBrowser { return Success([scenario.title + ": not tried, it needs a browser: dafny-plus test --browser chromium"]); }
        stage := new PageScreen.Screen(view);
      case InBrowser(browser, file, address) =>
        var begun := PageBrowser.Begin(browser, file, address, file != "" || exists i :: 0 <= i < |scenario.parts| && UsesTime(scenario.parts[i]));
        if begun.Failure? { return Failure(Wrong([], [begun.error])); }
        stage := begun.value;
    }
    r := Play(stage, scenario);
    stage.Close();
  }

  predicate UsesTime(part: Moment) { !part.After? && IsAboutTime(part.step) }
  predicate IsAboutTime(step: Step) {
    match step
    case Page(act, _) => act.ToPass? || act.ToBe?
    case Steps(steps) => exists i :: 0 <= i < |steps| && IsAboutTime(steps[i])
    case _ => false
  }

  method Play(stage: Stage, scenario: Scenario) returns (r: Result<seq<string>, Wrong>)
    requires stage.Valid()
    modifies stage.Parts
    ensures stage.Valid() && fresh(stage.Parts - old(stage.Parts))
    decreases *
  {
    var story := Story();
    for i := 0 to |scenario.parts|
      invariant stage.Valid() && fresh(stage.Parts - old(stage.Parts))
    {
      match scenario.parts[i] {
        case Before(step) => story :- Do(stage, story, step, "given ");
        case Tried(step) => story :- Do(stage, story, step, "when  ");
        case After(check) => story :- Look(stage, story, check);
      }
    }
    if scenario.parts == [] || !scenario.parts[|scenario.parts| - 1].After? { return Failure(Wrong(story.log, [Unsaid])); }
    var look := stage.See();
    if look.Failure? { return Failure(Wrong(story.log, [look.error])); }
    var problems := Seen.Where(look.value.problems, (problem: string) => problem !in story.known);
    if problems != [] { return Failure(Wrong(story.log, Mapped(problems, (problem: string) => "the page does not handle that this went wrong: " + problem))); }
    return Success([]);
  }

  const NeedsBrowser := " needs a browser: try it with dafny-plus test --browser chromium, and say .OnlyInBrowser() after the title of the scenario"

  method Do(stage: Stage, story: Story, step: Step, word: string) returns (r: Result<Story, Wrong>)
    requires stage.Valid()
    modifies stage.Parts
    ensures stage.Valid() && fresh(stage.Parts - old(stage.Parts))
    decreases *
  {
    match step {
      case Impossible(why) => return Failure(Wrong(story.log, [why]));
      case Steps(steps) =>
        var now := story;
        for i := 0 to |steps|
          invariant stage.Valid() && fresh(stage.Parts - old(stage.Parts))
        {
          now :- Do(stage, now, steps[i], word);
        }
        return Success(now);
      case Page(act, words) =>
        var log := story.log + [word + words];
        var isForBrowser := act.ToSize? || act.ToPrefer? || act.ToBeIn?;
        if isForBrowser && !stage.IsBrowser() { return Failure(Wrong(log, ["this" + NeedsBrowser])); }
        var isAround := isForBrowser || act.ToAnswer? || act.ToAnswerCall? || act.ToAnswerScript? || act.ToSave? || act.ToBe?;
        if (act.ToSave? || act.ToBe? || act.ToBeIn?) && story.isOpen { return Failure(Wrong(log, ["the page is open already: say this before"])); }
        var now := story;
        if !isAround && !act.ToOpen? { now :- Opened(stage, story); }
        var done := stage.Do(act);
        if done.Failure? { r := Wrongly(stage, now.isOpen, log, done.error); return; }
        return Success(now.(isOpen := now.isOpen || !isAround, log := log));
      case With(what, use) =>
        var now :- Opened(stage, story);
        var log := now.log + [word + use.Describe() + what.Describe()];
        if use.PointedAt? && !stage.IsBrowser() { return Failure(Wrong(log, ["pointing at something" + NeedsBrowser])); }
        // In a browser, until it is there and takes it.
        var start := Clock.UnixMilliseconds();
        while true
          invariant stage.Valid() && fresh(stage.Parts - old(stage.Parts))
          decreases *
        {
          var look := stage.See();
          if look.Failure? { return Failure(Wrong(log, [look.error])); }
          var act := ActOf(look.value.page, what, use);
          var why := "";
          if act.Failure? { why := act.error; } else {
            var done := stage.Do(act.value);
            if done.Success? { return Success(now.(log := log)); }
            why := done.error;
            // The page changed just then.
            if !Text.Contains(why, "not attached") { r := Wrongly(stage, true, log, why); return; }
          }
          var time := Clock.UnixMilliseconds();
          if !stage.IsBrowser() || time > start + Patience { r := Wrongly(stage, true, log, why); return; }
          Clock.Sleep(30);
        }
    }
  }

  method Opened(stage: Stage, story: Story) returns (r: Result<Story, Wrong>)
    requires stage.Valid()
    modifies stage.Parts
    ensures stage.Valid() && fresh(stage.Parts - old(stage.Parts))
    decreases *
  {
    if story.isOpen { return Success(story); }
    var done := stage.Do(ToOpen("/"));
    return if done.Success? then Success(story.(isOpen := true)) else Failure(Wrong(story.log + ["      open /"], [done.error]));
  }

  // What to do with this element, or why that cannot be.
  function ActOf(page: Seen.Seen, what: Seen.What, use: Use): Result<Act, string> {
    var it :- Seen.Find(page, what);
    var field := Seen.Meant(page, it);
    var at := if use.Clicked? || use.PointedAt? then it else field;
    var node := Seen.At(page, at);
    if Seen.IsOffAt(page, field) then Failure(Seen.Naming(page, field) + " is off")
    else match use
      case Clicked => Success(ToClick(at))
      case PointedAt => Success(ToPointAt(at))
      case Left => Success(ToLeave(at))
      case Pressed(key) =>
        if PageRules.TakesFocus(node) then Success(ToPress(at, key)) else Failure(Seen.Naming(page, at) + " cannot get the keys: it is no field, button or link, and has no tabindex")
      case Typed(text) => (match PageRules.CannotWrite(node, text) case None => Success(ToType(at, text)) case Some(why) => Failure(Seen.Naming(page, at) + " " + why))
      case Ticked(on) =>
        if !Seen.IsTickBox(node) then Failure(Seen.Naming(page, at) + " is nothing to tick")
        else if !on && Seen.Role(node) == "radio" then Failure(Seen.Naming(page, at) + " cannot be unticked: only another one of its group does that")
        else Success(ToTick(at, on))
      case Chosen(option) =>
        if !(node.Element? && node.name == "select") then Failure(Seen.Naming(page, at) + " has no options")
        else
          var options := Seen.AllPaths(node, (one: Seen.Seen) => one.Element? && one.name == "option");
          var those := Seen.Where(options, (one: Seen.Path) => Seen.Reads(Seen.At(node, one), option) || Seen.At(node, one).Attribute("value") == Some(option));
          if |those| == 0 then
            Failure("there is no option \"" + option + "\", but " + Text.Join(Seen.Mapped(options, (one: Seen.Path) => "\"" + Seen.Words(Seen.At(node, one)) + "\""), ", "))
          else Success(ToChoose(at, ValueOf(Seen.At(node, those[0]))))
  }

  // An option without a value has its words.
  function ValueOf(option: Seen.Seen): string { option.Attribute("value").GetOr(Seen.Words(option)) }

  // In a browser, until it is true.
  method Look(stage: Stage, story: Story, check: Check) returns (r: Result<Story, Wrong>)
    requires stage.Valid()
    modifies stage.Parts
    ensures stage.Valid() && fresh(stage.Parts - old(stage.Parts))
    decreases *
  {
    var now :- Opened(stage, story);
    var log := now.log + ["then  " + check.Describe()];
    if check.needsBrowser && !stage.IsBrowser() { return Failure(Wrong(log, ["this" + NeedsBrowser])); }
    var start := Clock.UnixMilliseconds();
    while true
      invariant stage.Valid() && fresh(stage.Parts - old(stage.Parts))
      decreases *
    {
      var look := stage.See(check.styles);
      if look.Failure? { return Failure(Wrong(log, [look.error])); }
      var problems := ProblemsWith(look.value, check);
      if problems == [] {
        var known := if Text.StartsWith(check.words, ComplainsWord) then [check.words[|ComplainsWord|..]] else [];
        return Success(now.(log := log, known := now.known + known));
      }
      var time := Clock.UnixMilliseconds();
      if !stage.IsBrowser() || time > start + Patience { return Failure(Wrong(log + Says(look.value), problems + Unhandled(look.value, now.known))); }
      Clock.Sleep(30);
    }
  }

  function ProblemsWith(look: PageStage.Look, check: Check): seq<string> {
    match check.what
    case None => check.problems(look, [])
    case Some(what) =>
      match Seen.Find(look.page, what)
      case Failure(why) => [why]
      case Success(path) => check.problems(look, if what.isArea then path else Seen.Meant(look.page, path))
  }

  function Unhandled(look: PageStage.Look, known: seq<string>): seq<string> {
    Mapped(Seen.Where(look.problems, (problem: string) => problem !in known), (problem: string) => "and the page does not handle that this went wrong: " + problem)
  }

  function Says(look: PageStage.Look): seq<string> { ["      the page at " + look.address + " says: " + Shortly(Seen.Words(look.page))] }

  method Wrongly(stage: Stage, isOpen: bool, log: seq<string>, why: string) returns (r: Result<Story, Wrong>)
    requires stage.Valid()
    modifies stage.Parts
    ensures stage.Valid() && fresh(stage.Parts - old(stage.Parts))
    ensures r.Failure?
    decreases *
  {
    if !isOpen { return Failure(Wrong(log, [why])); }
    var look := stage.See();
    return Failure(Wrong(log + (if look.Success? then Says(look.value) else []), [why]));
  }

  // ---------------------------------------------------------------- for the methods that derive writes

  // Tries it, and prints what is wrong. `values` are the case, as it is in the file, or "".
  method Holds(site: Site, scenario: Scenario, values: string := "") returns (ok: bool)
    decreases *
  {
    var done := Try(site, scenario);
    TellOne(scenario.title, done, values);
    ok := done.Success?;
  }
}
