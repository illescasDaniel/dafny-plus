// Plus.PageTest: tests of web pages made with Plus.Ui, as given, when, then.
//
//   function {:scenario} TicksOff(): Scenario {
//     Scenario("ticking lowers the count")
//       .Given(Added("Call Ana"))
//       .When(Click("Call Ana"))
//       .Then(Shows("0 of 1 left"))
//   }
//
// A scenario is a value and does nothing by itself. `dafny-plus derive tests` writes the {:test} methods that try them: without a browser, or in the one
// that `dafny-plus test --browser` names.
module Plus.PageTest {
  import opened Std.Wrappers
  import opened Seen
  import See = Seen
  import opened PageStage
  import Date
  import Env
  import Format
  import Values = Json
  import Like
  import S = Schema
  import Text
  import Ui

  // ---------------------------------------------------------------- scenarios

  // `parts` in the order in which they happen. The page opens at "/" for the first thing that somebody does or looks at.
  datatype Scenario = Scenario(title: string, parts: seq<Moment> := [], isForBrowser: bool := false)
  {
    // What is there before.
    function Given(step: Step): Scenario { this.(parts := parts + [Before(step)]) }

    // What is tried.
    function When(step: Step): Scenario { this.(parts := parts + [Tried(step)]) }

    // What there is to see then. After it, there can be another When.
    function Then(check: Check): Scenario { this.(parts := parts + [After(check)]) }

    // Without a browser it is not tried, and the test says so.
    function OnlyInBrowser(): Scenario { this.(isForBrowser := true) }
  }

  datatype Moment = Before(step: Step) | Tried(step: Step) | After(check: Check)

  // ---------------------------------------------------------------- steps

  // What somebody does, or what is around the page. Steps are values, so a function can make one of others: function Added(text: string): Step.
  datatype Step =
    // To something on the page.
    | With(what: What, use: Use)
    // To the page, or around it. `words` say what it is.
    | Page(act: Act, words: string)
    // One after the other.
    | Steps(steps: seq<Step>)
    // A step that cannot be: a mistake in the test.
    | Impossible(why: string)
  {
    // When several are called the same, the one in the list item, the row, the card, the section or the form where this can be read.
    function Inside(name: string): Step {
      if With? then this.(what := what.Inside(name)) else Impossible("Inside is for a step with something on the page, right after it")
    }

    // The one that is a "button", a "link", a "checkbox", a "heading", and so on: the roles of ARIA.
    function Role(role: string): Step {
      if With? then this.(what := what.(role := role)) else Impossible("Role is for a step with something on the page, right after it")
    }
  }

  datatype Use = Clicked | Typed(text: string) | Ticked(on: bool) | Chosen(option: string) | Pressed(key: string) | Left | PointedAt
  {
    function Describe(): string {
      match this
      case Clicked => "click " case Typed(text) => "type " + Quoted(text) + " into " case Ticked(on) => if on then "tick " else "untick "
      case Chosen(option) => "choose " + Quoted(option) + " in " case Pressed(key) => "press " + key + " in " case Left => "leave " case PointedAt => "point at "
    }
  }

  function Quoted(text: string): string { "\"" + text + "\"" }

  // Something is found by its label, its words, its hint, its title or its name; "#x" is its id or its data-testid.
  function Click(what: string): Step { With(What(what), Clicked) }
  // Instead of what is there.
  function Type(what: string, text: string): Step { With(What(what), Typed(text)) }
  function Tick(what: string): Step { With(What(what), Ticked(true)) }
  function Untick(what: string): Step { With(What(what), Ticked(false)) }
  // An option of a list, by its words or its value.
  function Choose(what: string, option: string): Step { With(What(what), Chosen(option)) }
  // A key, with its name in browsers: "Enter", "Escape", "ArrowDown". In a browser also several, "Control+a".
  function Press(what: string, key: string): Step {
    if |key| == 1 && key != " " then Impossible("Press is for keys such as Enter; for letters there is Type") else With(What(what), Pressed(key))
  }
  // Whoever wrote in this field is done with it, and goes elsewhere: OnChange and OnBlur hear that. A click on something else does the same.
  function Leave(what: string): Step { With(What(what), Left) }
  // With the mouse. Needs a browser.
  function PointAt(what: string): Step { With(What(what), PointedAt) }

  // The page at this address, from the beginning: "/notes/3". What it saved is still there.
  function Visit(path: string): Step {
    if Text.StartsWith(path, "/") then Page(ToOpen(path), "open " + path) else Impossible("Visit(\"" + path + "\"): the address of a page begins with /")
  }
  const Back := Page(ToGoBack, "go back")
  const Forward := Page(ToGoForward, "go forward")
  const Reload := Page(ToReload, "load the page again")
  // Before the page is opened: ItIs("2026-12-30"), or ItIs("2026-12-30T08:30:00Z"). It is 1970-01-01 otherwise.
  function ItIs(time: string): Step {
    match Date.ParseUnix(if |time| == 10 then time + "T00:00:00Z" else time)
    case Success(milliseconds) => Page(ToBe(milliseconds), "it is " + time)
    case Failure(_) => Impossible("\"" + time + "\" is no time: write it as 2026-12-30 or 2026-12-30T08:30:00Z")
  }
  // For what waits and what repeats. The clock of the page stands still otherwise.
  function TimePasses(milliseconds: nat): Step { Page(ToPass(milliseconds), Format.Nat(milliseconds) + " ms pass") }
  // An event of the window, see use.On.
  function Hears(event: string): Step { Page(ToHear(event), "the window hears " + event) }

  // ---- the window, the system and the place of the user. These need a browser.

  // The inside of the window, in pixels of CSS. It is 1280 x 720 otherwise.
  function WindowIs(width: nat, height: nat): Step {
    var words := "the window is " + Format.Nat(width) + " x " + Format.Nat(height);
    if 1 <= width <= WidestWindow && 1 <= height <= WidestWindow then Page(ToSize(width, height), words)
    else Impossible(words + ", and can only have from 1 to " + Format.Nat(WidestWindow) + " pixels in each direction")
  }
  // Chromium refuses more, and takes 0 for no size at all.
  const WidestWindow := 10_000_000
  // What the page finds with prefers-color-scheme. It is light otherwise.
  const PrefersDark := Page(ToPrefer(true), "the system is dark")
  const PrefersLight := Page(ToPrefer(false), "the system is light")
  // Before the page is opened: InTimeZone("Pacific/Auckland"). It is UTC otherwise.
  function InTimeZone(zone: string): Step {
    if zone == "" then Impossible("a time zone has a name, such as Europe/Madrid") else Page(ToBeIn(zone), "the time zone is " + zone)
  }

  // ---- what is around the page. It holds from then on, also for requests that wait already; one without an answer waits.

  function Answers(url: string, status: nat := 200, body: string := ""): Step { AnswersTo("", url, status, body) }
  // Only for this verb: AnswersTo("DELETE", "/notes/1", 204).
  function AnswersTo(verb: string, url: string, status: nat := 200, body: string := ""): Step {
    if status < 100 || status > 599 then Impossible("no server answers with status " + Format.Nat(status))
    else Page(ToAnswer(verb, url, Some(PageStage.Reply(status, body))), (if verb == "" then "" else verb + " ") + url + " is answered with " + Format.Nat(status))
  }
  // With 200, and this value, written with its schema.
  function AnswersWith<T>(url: string, schema: S.Schema<T>, value: T): Step { Answers(url, 200, S.ToText(schema, value)) }
  function NoConnection(url: string): Step { Page(ToAnswer("", url, Some(PageStage.Reply(0, ""))), "there is no connection to " + url) }
  // Requests wait again.
  function NoAnswer(url: string): Step { Page(ToAnswer("", url, None), url + " does not answer") }

  // The functions of a desktop program around the page, see Plus.Desktop.
  function ProgramAnswers<T>(name: string, schema: S.Schema<T>, value: T): Step {
    Page(ToAnswerCall(name, Some(Success(S.ToText(schema, value)))), "the program answers " + name)
  }
  function ProgramRefuses(name: string, message: string): Step { Page(ToAnswerCall(name, Some(Failure(message))), "the program refuses " + name + ": " + message) }

  // The functions in JavaScript, see Plus.Ui.Script. Without a browser there are none but these.
  function ScriptAnswers<T>(name: string, schema: S.Schema<T>, value: T): Step {
    Page(ToAnswerScript(name, Some(Success(S.ToText(schema, value)))), "the script answers " + name)
  }
  function ScriptRefuses(name: string, message: string): Step { Page(ToAnswerScript(name, Some(Failure(message))), "the script refuses " + name + ": " + message) }
  // It goes on until a later step says how it ends, as one that plays a sound.
  function ScriptWaits(name: string): Step { Page(ToAnswerScript(name, None), "the script goes on with " + name) }

  // What use.Saved(name, schema, ...) finds when the page is opened.
  function Saved<T>(name: string, schema: S.Schema<T>, value: T): Step { Page(ToSave(name, S.ToText(schema, value)), name + " is saved") }

  // ---------------------------------------------------------------- checks

  // What should be true, in words, and what is wrong: [] when nothing is. `what`: something that has to be there for it, whose place it gets; without
  // one, the place is the whole page. `styles`: the properties of CSS that it asks for with Seen.Style, which takes a browser.
  datatype Check = Check(words: string, what: Option<What>, needsBrowser: bool, problems: (Look, Path) -> seq<string>, styles: seq<string> := [])
  {
    function Inside(name: string): Check { this.(what := Some(match what case Some(it) => it.Inside(name) case None => What(name, isArea := true))) }

    function Role(role: string): Check {
      match what
      case Some(it) => this.(what := Some(it.(role := role)))
      case None => this.(problems := (_, _) => ["Role is for a check of something on the page, right after it"])
    }

    function Describe(): string { words + match what case Some(it) => (if it.isArea then " in " else " ") + it.Describe() case None => "" }
  }

  function If(isFine: bool, problem: string): seq<string> { if isFine then [] else [problem] }

  // Somebody can read this, all of it in one part of the page.
  function Shows(text: string): Check {
    Check("shows " + Quoted(text), None, false, (look: Look, at: Path) => If(See.Says(See.At(look.page, at), text), "it is not there"))
  }
  function DoesNotShow(text: string): Check {
    Check("does not show " + Quoted(text), None, false, (look: Look, at: Path) => If(!See.Says(See.At(look.page, at), text), "it is there"))
  }

  // There is something that is called this, once: a button, a field, a picture.
  function Has(what: string): Check { Check("has", Some(What(what)), false, (_, _) => []) }
  // There are so many: Count("listitem", 3).
  function Count(role: string, count: nat): Check {
    Check("has " + Format.Nat(count) + " " + role, None, false, (look: Look, at: Path) =>
      var there := |See.AllPaths(See.At(look.page, at), (node: Seen) => node.Element? && node.isVisible && See.Role(node) == role)|;
      If(there == count, "there are " + Format.Nat(there)))
  }

  function HasValue(what: string, value: string): Check {
    Check("the value " + Quoted(value) + " is in", Some(What(what)), false, (look: Look, at: Path) =>
      var it := See.At(look.page, at);
      if !See.IsField(it) then ["it is no field"] else If(it.value == value, "it is " + Quoted(it.value)))
  }
  function IsTicked(what: string): Check { Check("ticked is", Some(What(what)), false, Ticks(true)) }
  function IsNotTicked(what: string): Check { Check("not ticked is", Some(What(what)), false, Ticks(false)) }
  function Ticks(on: bool): (Look, Path) -> seq<string> {
    (look: Look, at: Path) =>
      var it := See.At(look.page, at);
      if !See.IsTickBox(it) then ["it is nothing to tick"] else If(it.isTicked == on, if on then "it is not ticked" else "it is ticked")
  }
  function IsOff(what: string): Check { Check("off is", Some(What(what)), false, (look: Look, at: Path) => If(See.IsOffAt(look.page, at), "it is on")) }
  function IsOn(what: string): Check { Check("on is", Some(What(what)), false, (look: Look, at: Path) => If(!See.IsOffAt(look.page, at), "it is off")) }

  function IsAt(address: string): Check {
    Check("the address is " + address, None, false, (look: Look, _: Path) => If(look.address == address, "it is " + look.address))
  }

  // The page sent a request like this, with JSON that has these places: Asked("POST", "/notes", [("text", Like.Is("milk"))]).
  function Asked(verb: string, url: string, fields: Like.Fields := []): Check { Heard(verb, url, fields, verb + " " + url) }
  function DidNotAsk(verb: string, url: string): Check {
    Check("does not ask " + verb + " " + url, None, false, (look: Look, _: Path) =>
      If(!exists asked <- look.asked :: asked.verb == verb && asked.url == url, "it did"))
  }
  // The page called this function of the desktop program.
  function Called(name: string, fields: Like.Fields := []): Check { Heard("", name, fields, "the program for " + name) }

  // The page called this function in JavaScript.
  function Ran(name: string, fields: Like.Fields := []): Check { Heard("script", name, fields, "the script for " + name) }

  function Heard(verb: string, url: string, fields: Like.Fields, words: string): Check {
    Check("asks " + words, None, false, (look: Look, _: Path) =>
      var those := See.Where(look.asked, (asked: PageStage.Asked) => asked.verb == verb && asked.url == url);
      if those == [] then ["it did not. It asked for " + if look.asked == [] then "nothing"
        else Text.Join(See.Mapped(look.asked, (asked: PageStage.Asked) => if asked.verb == "" then asked.url else asked.verb + " " + asked.url), ", ")]
      else if exists one <- those :: ProblemsOf(one, fields) == [] then []
      else ProblemsOf(those[|those| - 1], fields))
  }

  function ProblemsOf(asked: PageStage.Asked, fields: Like.Fields): seq<string> {
    if fields == [] then []
    else match Values.Parse(asked.body)
      case Success(json) => Like.Problems(json, fields)
      case Failure(error) => ["what it sent is not JSON: " + Values.Describe(error)]
  }

  // Something stopped with this message and the page did not say so: without this check, that fails the scenario.
  function Complains(message: string): Check {
    Check(ComplainsWord + message, None, false, (look: Look, _: Path) => If(message in look.problems, "it does not"))
  }
  const ComplainsWord := "complains: "

  // ---- these need a browser

  function IsVisible(what: string): Check {
    Check("visible is", Some(What(what)), true, (look: Look, at: Path) => If(See.IsShown(look.page, at), "it cannot be seen"))
  }
  // It is there, but nobody sees it.
  function IsHidden(what: string): Check {
    Check("hidden is", Some(What(what)), true, (look: Look, at: Path) => If(!See.IsShown(look.page, at), "it can be seen"))
  }
  // It gets the keys.
  function HasFocus(what: string): Check {
    Check("the focus is on", Some(What(what)), true, (look: Look, at: Path) =>
      var it := See.At(look.page, at);
      if it.Element? && it.hasFocus then [] else ["it is on " + match See.FirstPath(look.page, (node: Seen) => node.Element? && node.hasFocus)
        case Some(other) => if other == [] then "nothing" else See.Place(look.page, other) case None => "nothing"])
  }

  // The computed value of a property of CSS, as the browser writes it: HasStyle("#total", "color", "rgb(0, 0, 0)").
  function HasStyle(what: string, property: string, value: string): Check {
    Check(property + " " + Quoted(value) + " is the style of", Some(What(what)), true, (look: Look, at: Path) =>
      match See.At(look.page, at).Style(property)
      case None => ["the browser does not say it"]
      case Some("") => If(value == "", "it has no value. A property such as border has none when its parts differ: ask for one of them, such as border-top-width")
      case Some(found) => If(found == value, "it is " + Quoted(found)),
      [property])
  }

  // ---------------------------------------------------------------- where it is tried

  // `file`: the page as `dafny-plus build` makes it; "" for one that runs somewhere, at "http://localhost:8080". Those answer themselves what no step
  // answers, and what the scenarios change there stays.
  datatype Site =
    | OnScreen(view: Ui.Hooks -> Ui.Html)
    | InBrowser(browser: string, file: string, address: string)
    | Nowhere(why: string)

  // The page of the program, as [page] in lemmata.toml names it: without a browser, or in the one that `dafny-plus test --browser NAME` says.
  method PageOf(view: Ui.Hooks -> Ui.Html) returns (site: Site) {
    var browser := Env.Get("PLUS_BROWSER");
    var file := Env.Get("PLUS_PAGE");
    return match (browser, file)
      case (Some(name), _) =>
        if name == "" then OnScreen(view)
        else if file.GetOr("") == "" then Nowhere("there is no page for " + name + ": say which one it is with [page] in lemmata.toml")
        else InBrowser(name, file.value, "")
      case _ => OnScreen(view);
  }

  // Always without a browser: for a component, which is no page of its own.
  function WithoutBrowser(view: Ui.Hooks -> Ui.Html): Site { OnScreen(view) }

  // A page that runs somewhere, in "chromium", "firefox" or "webkit".
  function OnAddress(address: string, browser: string := "chromium"): Site {
    if !Text.StartsWith(address, "http://") && !Text.StartsWith(address, "https://") then Nowhere("\"" + address + "\" is no address: it begins with http:// or https://")
    else InBrowser(browser, "", if Text.EndsWith(address, "/") && |address| > 0 then address[..|address| - 1] else address)
  }
}
