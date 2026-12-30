// What tries the scenarios of Plus.Test. The methods that derive writes call Holds; TryAll is for programs, and Try for what wants to do something else
// with the result.
module Plus.TestRun {
  import opened Std.Wrappers
  import opened Plans
  import opened Test
  import Console
  import Db
  import Format
  import Values = Json
  import TestExplore
  import TestShapes
  import Text
  import Url
  import Utf8
  import Web
  import Http.Client
  import Message = Http.Message

  // ---------------------------------------------------------------- trying

  // Who asks, everybody's token, and what was answered last. `sent` counts the requests. `log` is what happened, for when something is wrong,
  // and `notes` are for people to know when nothing is.
  datatype Stage = Stage(who: string := "", tokens: map<string, string> := map[], last: Option<Web.Answer> := None, sent: nat := 0, log: seq<string> := [], notes: seq<string> := [])
  {
    function Token(): Message.Headers { if who in tokens then [("Authorization", "Bearer " + tokens[who])] else [] }
  }

  // What happened, and what is wrong.
  datatype Wrong = Wrong(log: seq<string>, problems: seq<string>)

  // What there is to know about it when nothing is wrong.
  method Try(site: Site, scenario: Scenario) returns (r: Result<seq<string>, Wrong>)
    decreases *
  {
    if site.Nowhere? { return Failure(Wrong([], [site.why])); }
    var stage := Stage();
    for i := 0 to |scenario.parts| {
      match scenario.parts[i] {
        case Before(step) => stage :- Do(site, stage, step, true, "given ");
        case Tried(step) =>
          var before := stage.sent;
          stage :- Do(site, stage, step, false, "when  ");
          if stage.sent == before { return Failure(Wrong(stage.log, ["this When sends no request: use Given for it"])); }
        case After(check) =>
          if stage.last.None? { return Failure(Wrong(stage.log, ["then  " + check.what + ": nothing was asked"])); }
          var problems := check.problems(stage.last.value);
          if problems != [] { return Failure(Wrong(stage.log + ["then  " + check.what], problems)); }
      }
    }
    return Success(stage.notes);
  }

  // `isGiven`: it has to go well.
  method Do(site: Site, stage: Stage, step: Step, isGiven: bool, word: string) returns (r: Result<Stage, Wrong>)
    decreases *
  {
    match step {
      case Impossible(why) => return Failure(Wrong(stage.log, [why]));
      case LogIn(name, token) => return Success(stage.(who := name, tokens := stage.tokens[name := token]));
      case By(name, step) =>
        if name != "" && name !in stage.tokens { return Failure(Wrong(stage.log, [name + " did not log in"])); }
        var done :- Do(site, stage.(who := name), step, isGiven, word);
        return Success(done.(who := stage.who));
      case Steps(steps) =>
        var now := stage;
        for i := 0 to |steps| { now :- Do(site, now, steps[i], isGiven, word); }
        return Success(now);
      case Next(make) =>
        if stage.last.None? { return Failure(Wrong(stage.log, ["there is no answer yet to go on from"])); }
        match make(stage.last.value) {
          case Failure(why) => return Failure(Wrong(stage.log, [why]));
          case Success(next) => r := Do(site, stage, next, isGiven, word); return;
        }
      case Wander(endpoints, requests, seed) => r := Wandered(site, stage, endpoints, requests, seed, word); return;
      case InDatabase(plan) =>
        var log := stage.log + [word + "something in the database"];
        match site {
          case Here(_, Some(db)) =>
            var done := Perform(db, plan);
            return match done case Success(_) => Success(stage.(log := log)) case Failure(reason) => Failure(Wrong(log, [WhyStopped(reason)]));
          case Here(_, None) => return Failure(Wrong(log, ["the service has no database"]));
          case There(address, _) => return Failure(Wrong(log, [address + " is somewhere else, and Stored needs the database of a service in this program: use requests here, or try the scenario in process"]));
          case Nowhere(why) => return Failure(Wrong(log, [why]));
        }
      case Send(verb, path, query, headers, body, _) =>
        var log := stage.log + [word + (if stage.who == "" then "" else stage.who + ": ") + Message.MethodName(verb) + " " + path
          + (if query == [] then "" else "?" + Url.FormatQuery(query)) + (if body == "" then "" else " " + Shortly(body))];
        if '{' in path { return Failure(Wrong(log, ["there is no value for a {name} in the path: say With(name, value)"])); }
        var sent := Exchange(site, Message.Request(verb, path, Url.FormatQuery(query), headers + stage.Token(), Utf8.Encode(body)));
        if sent.Failure? { return Failure(Wrong(log, [sent.error])); }
        var response := sent.value;
        var answer := Web.Answer(response.status, response.BodyText().GetOr(""), response);
        log := log + ["      -> " + Format.Nat(answer.status) + " " + Shortly(answer.text)];
        if isGiven && answer.status >= 400 { return Failure(Wrong(log, ["what is given has to go well"])); }
        return Success(stage.(last := Some(answer), sent := stage.sent + 1, log := log));
    }
  }

  // Asks each endpoint in turn. What was accepted changes the service, so that later requests find something there.
  method Wandered(site: Site, stage: Stage, all: seq<TestExplore.Known>, requests: nat, seed: nat, word: string) returns (r: Result<Stage, Wrong>)
    decreases *
  {
    var endpoints := WithoutFiles(all);
    if endpoints == [] || requests < |endpoints| {
      return Failure(Wrong(stage.log, ["there is nothing to explore, or fewer requests than endpoints"]));
    }
    var dice, accepted := TestShapes.Dice(seed), {};
    var log := stage.log + [word + "Explore, with " + Format.Nat(requests) + " requests from seed " + Format.Nat(seed)];
    for i := 0 to requests {
      var known := endpoints[i % |endpoints|];
      var wish;
      wish, dice := TestExplore.Make(dice, known);
      var sent := Exchange(site, Message.Request(wish.verb, wish.path, Url.FormatQuery(wish.query), wish.headers + stage.Token(), Utf8.Encode(wish.body)));
      var here := log + ["      request " + Format.Nat(i + 1) + ": " + Message.MethodName(wish.verb) + " " + wish.path
        + (if wish.query == [] then "" else "?" + Url.FormatQuery(wish.query)) + (if wish.body == "" then "" else " " + Shortly(wish.body))];
      if sent.Failure? { return Failure(Wrong(here, [sent.error])); }
      var text := sent.value.BodyText().GetOr("");
      var surprise := TestExplore.Surprise(known, wish.wrong, sent.value.status, text);
      if surprise.Some? {
        return Failure(Wrong(here + ["      -> " + Format.Nat(sent.value.status) + " " + Shortly(text)], [known.Name() + ": " + surprise.value]));
      }
      if sent.value.status < 400 { accepted := accepted + {known.Name()}; }
    }
    // Endpoints that never said yes were hardly tried: nobody is logged in, or they need something that is not there.
    var never := [];
    for i := 0 to |endpoints| {
      if endpoints[i].Name() !in accepted { never := never + [endpoints[i].Name()]; }
    }
    if accepted == {} { return Failure(Wrong(log, ["every request was refused: does somebody have to log in first?"])); }
    var notes := if never == [] then [] else ["Explore had only refusals from " + Text.Join(never, ", ")];
    return Success(stage.(sent := stage.sent + requests, log := log, notes := stage.notes + notes));
  }

  function WithoutFiles(all: seq<TestExplore.Known>): seq<TestExplore.Known> {
    if all == [] then [] else (if all[0].HasFiles() then [] else [all[0]]) + WithoutFiles(all[1..])
  }

  method Exchange(site: Site, request: Message.Request) returns (r: Result<Message.Response, string>)
    decreases *
  {
    match site {
      case Here(site, _) =>
        var response := site.Handle(request);
        return Success(response);
      case There(address, options) =>
        var url := address + request.path + (if request.query == "" then "" else "?" + request.query);
        var got := Client.Send(request.verb, url, request.headers, request.body, options);
        return match got case Success(response) => Success(response) case Failure(error) => Failure(address + " does not answer: " + WhyNot(error));
      case Nowhere(why) => return Failure(why);
    }
  }

  function WhyNot(error: Client.Error): string {
    match error
    case InvalidUrl(url) => url + " is no address"
    case ConnectionFailed(message) => message
    case TlsFailed(message) => message
    case Timeout => "it takes too long"
    case TooLarge(_) => "the answer is too long"
    case Other(message) => message
  }

  function WhyStopped(reason: Reason): string {
    match reason
    case Broken(error) => Db.Describe(error)
    case Refused(status, message) => Format.Nat(status) + " " + message
    case _ => reason.message
  }

  function Shortly(text: string): string {
    var line := if |text| > 0 && text[|text| - 1] == '\n' then text[..|text| - 1] else text;
    if |line| <= 500 then line else line[..500] + "..."
  }

  // ---------------------------------------------------------------- for the methods that derive writes

  // Tries it, and prints what is wrong. `values` are the case, as it is in the file, or "".
  method Holds(site: Site, scenario: Scenario, values: string := "") returns (ok: bool)
    decreases *
  {
    var done := Try(site, scenario);
    match site { case Here(_, Some(db)) => db.Close(); case _ => }
    if values == "" && (done.Failure? || done.value != []) { Begin(); }
    Tell(scenario.title + (if values == "" then "" else "   " + values), done, values != "");
    ok := done.Success?;
  }

  // For a program that tries scenarios itself, one after the other, all on the same site: how many failed.
  method TryAll(site: Site, scenarios: seq<Scenario>) returns (failed: nat)
    decreases *
  {
    failed := 0;
    for i := 0 to |scenarios| {
      var done := Try(site, scenarios[i]);
      Tell(scenarios[i].title, done, true);
      if done.Failure? { failed := failed + 1; }
    }
  }

  method Tell(name: string, done: Result<seq<string>, Wrong>, isAll: bool) {
    match done {
      case Success(notes) =>
        if isAll { var _ := Console.WriteLine("  ok      " + name); }
        for i := 0 to |notes| { var _ := Console.WriteLine("  note    " + notes[i]); }
      case Failure(wrong) =>
        var lines := ["  FAILED  " + name] + Mapped(wrong.log, (line: string) => "            " + line)
          + Mapped(wrong.problems, (line: string) => "          ! " + line);
        var _ := Console.WriteLine(Text.Join(lines, "\n"));
    }
  }

  // Behind the name of the method, which `dafny test` prints without an end of the line.
  method Begin() { var _ := Console.WriteLine(""); }

  // A case of a list that is made somewhere else, so that its values are not in the file: "3: \"milk\", 201".
  function Case(i: nat, values: seq<string>): string { Format.Nat(i + 1) + ": " + Text.Join(values, ", ") }

  function OfText(text: string): string { Shortly(Values.WriteString(text)) }
  function OfInt(n: int): string { Format.Int(n) }
  function OfBool(b: bool): string { if b then "true" else "false" }

  function Summary(failed: nat, all: nat): string { Format.Nat(failed) + " of " + Format.Nat(all) + " cases failed, see above" }
}
