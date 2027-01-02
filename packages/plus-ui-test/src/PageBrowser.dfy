// Plus.PageBrowser: a page in Chromium, Firefox or WebKit, which Playwright drives. It needs Node, and Playwright in the folder e2e, in this one, or
// installed for all: npm install --prefix e2e @playwright/test && npx --prefix e2e playwright install chromium
module Plus.PageBrowser {
  import opened Std.Wrappers
  import opened Json
  import opened PageStage
  import PageDriver
  import Process
  import Seen

  // How long anything may take, in milliseconds: more than Playwright waits itself.
  const Patience := 60_000
  // The first start of a browser, and for a long time that passes in the page.
  const LongPatience := 600_000

  class Real extends Stage {
    const driver: Process.Talking
    // The last Look, which says what a path is.
    var shown: Seen.Seen

    ghost predicate Valid()
      reads this, Parts
      ensures Valid() ==> this in Parts
    {
      this in Parts
    }

    predicate IsBrowser() { true }

    constructor (driver: Process.Talking)
      ensures Valid() && fresh(Parts - {this}) && Parts == {this}
    {
      this.driver, shown := driver, Seen.Letters("");
      Parts := {this};
    }

    // What the driver says to it.
    method Tell(what: string, more: seq<(string, Json)>) returns (r: Result<Json, string>)
    {
      var _ := driver.Say(Write(Object([("what", String(what))] + more)));
      var said := driver.Hear(if what in ["start", "wait"] then LongPatience else Patience);
      match said {
        case Success(Some(line)) =>
          return match Parse(line)
            case Success(Object(fields)) => (match Get(fields, "error") case Some(String(why)) => Failure(why) case _ => Success(Get(fields, "is").GetOr(Null)))
            case _ => Failure("the browser says something else: " + line);
        case Success(None) => return Failure("the browser has ended");
        case Failure(_) =>
          // An answer that comes later would be taken for that to another question.
          driver.Stop();
          return Failure("the browser does not answer");
      }
    }

    method See(styles: seq<string> := []) returns (r: Result<Look, string>)
      requires Valid()
      modifies Parts
      ensures Valid() && fresh(Parts - old(Parts))
      decreases *
    {
      var said :- Tell("look", [("styles", Array(Seen.Mapped(styles, (name: string) => String(name))))]);
      var look :- LookOf(said).ToResult("the browser shows something else");
      shown := look.page;
      return Success(look);
    }

    method Do(act: Act) returns (r: Result<(), string>)
      requires Valid()
      modifies Parts
      ensures Valid() && fresh(Parts - old(Parts))
      decreases *
    {
      var (what, more) := match act
        case ToOpen(path) => ("open", [("path", String(path))])
        case ToClick(at) => ("click", [Which(shown, at)])
        case ToType(at, text) => ("type", [Which(shown, at), ("text", String(text))])
        case ToTick(at, on) => ("tick", [Which(shown, at), ("on", Bool(on))])
        case ToChoose(at, value) => ("choose", [Which(shown, at), ("text", String(value))])
        case ToPress(at, key) => ("press", [Which(shown, at), ("text", String(key))])
        case ToLeave(at) => ("leave", [Which(shown, at)])
        case ToPointAt(at) => ("hover", [Which(shown, at)])
        case ToGoBack => ("back", [])
        case ToGoForward => ("forward", [])
        case ToReload => ("reload", [])
        case ToPass(milliseconds) => ("wait", [("milliseconds", OfInt(milliseconds))])
        case ToHear(event) => ("hear", [("name", String(event))])
        case ToAnswer(verb, url, None) => ("forget", [("verb", String(verb)), ("url", String(url))])
        case ToAnswer(verb, url, Some(reply)) =>
          ("answer", [("verb", String(verb)), ("url", String(url)), ("status", OfInt(reply.status)), ("body", String(reply.body))])
        case ToAnswerCall(name, None) => ("forgetCall", [("name", String(name))])
        case ToAnswerCall(name, Some(Success(json))) => ("call", [("name", String(name)), ("json", String(json))])
        case ToAnswerCall(name, Some(Failure(why))) => ("call", [("name", String(name)), ("error", String(why))])
        case ToAnswerScript(name, None) => ("script", [("name", String(name))])
        case ToAnswerScript(name, Some(Success(json))) => ("script", [("name", String(name)), ("json", String(json))])
        case ToAnswerScript(name, Some(Failure(why))) => ("script", [("name", String(name)), ("error", String(why))])
        case ToSave(name, text) => ("save", [("name", String(name)), ("text", String(text))])
        case ToBe(now) => ("at", [("now", OfInt(now))])
        case ToSize(width, height) => ("size", [("width", OfInt(width)), ("height", OfInt(height))])
        case ToPrefer(isDark) => ("prefer", [("scheme", String(if isDark then "dark" else "light"))])
        case ToBeIn(zone) => ("zone", [("name", String(zone))]);
      var _ :- Tell(what, more);
      return Success(());
    }

    method Close()
      requires Valid()
      modifies Parts
      decreases *
    {
      driver.Stop();
    }
  }

  // `waits`: the clock of the page only goes when a step says so.
  method Begin(browser: string, file: string, address: string, waits: bool) returns (r: Result<Real, string>)
    ensures r.Success? ==> r.value.Valid() && fresh(r.value.Parts)
  {
    hide PageDriver.Program;      // a long text, which took the solver 20 s
    var driver := Process.Talk("node", ["--input-type=module", "-e", PageDriver.Program]);
    if driver.Failure? {
      return Failure(if driver.error == Process.NotFound("node") then "a browser needs Node, and there is no program node" else "Node does not start: " + Process.Describe(driver.error));
    }
    var made := new Real(driver.value);
    var begun := made.Tell("start", [("name", String(browser)), ("waits", Bool(waits))] + (if file == "" then [] else [("file", String(file))])
                                     + if address == "" then [] else [("address", String(address))]);
    if begun.Failure? {
      driver.value.Stop();
      return Failure(browser + " does not start: " + begun.error);
    }
    return Success(made);
  }

  // ---------------------------------------------------------------- what the driver says

  function Which(shown: Seen.Seen, at: Seen.Path): (string, Json) { ("n", OfInt(Seen.NumberOf(shown, at))) }

  function LookOf(json: Json): Option<Look> {
    match json
    case Object(fields) =>
      (match (Get(fields, "page"), Get(fields, "address"), Get(fields, "asked"), Get(fields, "errors"))
       case (Some(page), Some(String(address)), Some(Array(asked)), Some(Array(errors))) =>
         var page :- SeenOf(page);
         Some(Look(page, address, AllAsked(asked), Texts(errors)))
       case _ => None)
    case _ => None
  }

  function SeenOf(json: Json): Option<Seen.Seen> {
    match json
    case String(text) => Some(Seen.Letters(text))
    case Array(items) =>
      if |items| != 7 then None
      else
        (match (items[0], items[1], items[2], items[3], items[4], items[5], items[6])
         case (String(name), Array(attributes), String(value), Bool(isTicked), Bool(isVisible), Bool(hasFocus), Array(_)) =>
           var children :- AllSeen(items[6].items);
           Some(Seen.Element(name, Pairs(attributes), value, isTicked, isVisible, hasFocus, children))
         case _ => None)
    case _ => None
  }

  function AllSeen(all: seq<Json>): Option<seq<Seen.Seen>> {
    if all == [] then Some([])
    else
      var first :- SeenOf(all[0]);
      var rest :- AllSeen(all[1..]);
      Some([first] + rest)
  }

  function Pairs(all: seq<Json>): seq<(string, string)> { if all == [] then [] else PairOf(all[0]) + Pairs(all[1..]) }
  function PairOf(json: Json): seq<(string, string)> {
    if json.Array? && |json.items| == 2 && json.items[0].String? && json.items[1].String? then [(json.items[0].text, json.items[1].text)] else []
  }

  function Texts(all: seq<Json>): seq<string> { if all == [] then [] else (match all[0] case String(text) => [text] case _ => []) + Texts(all[1..]) }

  function AllAsked(all: seq<Json>): seq<Asked> {
    if all == [] then []
    else
      (match all[0]
       case Object(fields) => (match (Get(fields, "verb"), Get(fields, "url"), Get(fields, "body"))
         case (Some(String(verb)), Some(String(url)), Some(String(body))) => [Asked(verb, url, body)] case _ => [])
       case _ => []) + AllAsked(all[1..])
  }
}
