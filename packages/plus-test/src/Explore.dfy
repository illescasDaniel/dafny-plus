// Plus.TestExplore: requests made from what the endpoints say about themselves, and what an answer to one may be. Plus.TestRun sends them.
module Plus.TestExplore {
  import opened Std.Wrappers
  import opened TestShapes
  import Format
  import Json
  import Parse
  import Rest
  import S = Schema
  import Text
  import Url
  import Message = Http.Message

  // An endpoint, without what it does.
  datatype Known = Known(
    verb: Message.Method, path: string, parameters: seq<Rest.Parameter>, body: Rest.BodyShape, answers: seq<Rest.Answer>, needsToken: bool)
  {
    function Name(): string { Message.MethodName(verb) + " " + path }

    // Files are only sent by requests that somebody writes.
    predicate HasFiles() { body.MixedBodies? || (body.FormBody? && exists f <- body.fields :: f.shape == Rest.FileShape || f.isMany) }
  }

  function KnownOf<A>(endpoints: seq<Rest.Endpoint<A>>): seq<Known> {
    seq(|endpoints|, i requires 0 <= i < |endpoints| => var e := endpoints[i]; Known(e.verb, e.path, e.input.parameters, e.input.body, e.answers, e.needsToken))
  }

  // `isWrong`: something in it is what a schema refuses, and `wrong` says what.
  datatype Wish = Wish(verb: Message.Method, path: string, query: seq<(string, string)>, headers: Message.Headers, body: string, wrong: string)

  // A value as it is in a path or a query. None when it cannot be there, such as an object.
  function AsText(json: Json.Json): Option<string> {
    match json
    case String(text) => Some(text)
    case Number(m, e) => if e == 0 then Some(Format.Int(m)) else if -20 <= e < 0 then Some(Format.Decimal(m, (-e) as nat)) else None
    case Bool(value) => Some(if value then "true" else "false")
    case _ => None
  }

  // What the text means where this shape is asked for: "5" is a number for a number, and a text for a text.
  function Meant(text: string, shape: S.Shape): Json.Json {
    if shape.StringShape? || shape.ChoiceShape? then Json.String(text)
    else match Json.Parse(text) case Success(json) => json case Failure(_) => Json.String(text)
  }

  function Inner(shape: S.Shape): S.Shape { if shape.OptionShape? then shape.inner else shape }

  // One text for a parameter. Spoiled only when a schema surely refuses it.
  method Value(dice: Dice, shape: S.Shape, spoil: bool) returns (text: Option<string>, isWrong: bool, next: Dice) {
    var made;
    if spoil { made, next := Bad(dice, shape); } else { made, next := Good(dice, shape); }
    text := if made.Some? then AsText(made.value) else None;
    isWrong := spoil && text.Some? && !Fits(Meant(text.value, shape), shape);
  }

  // What it takes, in its address, its headers and its form.
  function Places(known: Known): seq<Rest.Parameter> { known.parameters + if known.body.FormBody? then known.body.fields else [] }

  method Make(dice: Dice, known: Known) returns (wish: Wish, next: Dice) {
    var (kind, d) := dice.Roll(2);
    next := d;
    // Which part is spoiled: a parameter, or the body.
    var all := Places(known);
    var parts := |all| + (if known.body.JsonBody? then 1 else 0);
    var spoiled := parts;
    if kind == 1 && parts > 0 { var (i, e) := next.Roll(parts); spoiled, next := i, e; }
    var path, query, headers, form, wrong := known.path, [], [], [], "";
    for i := 0 to |all| {
      var p := all[i];
      var (there, e) := next.Roll(3);
      next := e;
      if p.shape == Rest.FileShape || (p.isMany && !p.shape.ListShape?) { continue; }
      if !p.required && there == 0 && i != spoiled && !p.place.InPath? { continue; }
      var text, isWrong;
      text, isWrong, next := Value(next, if p.isMany then p.shape.item else Inner(p.shape), i == spoiled);
      if i == spoiled && p.required && !p.place.InPath? && there == 0 { wrong := p.name + " is not there"; continue; }
      if text.None? { if p.place.InPath? { path := Text.Replace(path, "{" + p.name + "}", "-"); } continue; }
      // A place in the path cannot be empty: that is another path.
      var value := if p.place.InPath? && text.value in ["", ".", ".."] then "-" else text.value;
      // An empty field of a form is as good as none.
      if isWrong && value == text.value && !(p.place.InForm? && !p.required && value == "") { wrong := p.name + " is " + Shortly(value); }
      match p.place {
        case InPath => path := Text.Replace(path, "{" + p.name + "}", Url.PercentEncode(value));
        case InQuery => query := query + [(p.name, value)];
        case InForm => form := form + [(p.name, value)];
        // A header has no lines and only simple letters.
        case InHeader => if IsPlain(value) { headers := headers + [(p.name, value)]; } else if isWrong { wrong := ""; }
        case InCookie => if IsPlain(value) { headers := headers + [("Cookie", p.name + "=" + value)]; } else if isWrong { wrong := ""; }
      }
    }
    var body := "";
    match known.body {
      case JsonBody(shape) =>
        var made;
        if spoiled == |all| && kind == 1 {
          made, next := Bad(next, shape);
          if made.Some? { wrong := "the body: " + Misfit(made.value, shape).GetOr(""); }
        } else { made, next := Good(next, shape); }
        body := if made.Some? then Json.Write(made.value) else "{}";
        headers := headers + [("Content-Type", "application/json")];
      case FormBody(_) => body, headers := Url.FormatQuery(form), headers + [("Content-Type", "application/x-www-form-urlencoded")];
      case BytesBody(contentType) => body, headers := "some bytes", headers + [("Content-Type", contentType)];
      case _ =>
    }
    wish := Wish(known.verb, path, query, headers, body, wrong);
  }

  predicate IsPlain(text: string) { text != "" && forall c <- text :: 'a' <= c <= 'z' || 'A' <= c <= 'Z' || '0' <= c <= '9' || c == '-' }

  function Shortly(text: string): string { if |text| <= 60 then "\"" + text + "\"" else "a text of " + Format.Nat(|text|) + " characters" }

  function AnswerFor(answers: seq<Rest.Answer>, status: nat): Option<Rest.Answer> {
    if answers == [] then None else if answers[0].status == status then Some(answers[0]) else AnswerFor(answers[1..], status)
  }

  // Those that every endpoint with this input can have; the documentation lists them by itself.
  predicate IsUsualRefusal(known: Known, status: nat) {
    (status in [400, 415, 422] && (known.parameters != [] || !known.body.NoBody?)) || (status == 401 && known.needsToken)
  }

  // What is wrong with this answer, or nothing.
  function Surprise(known: Known, wrong: string, status: nat, text: string): Option<string> {
    var said := AnswerFor(known.answers, status);
    if status >= 500 && said.None? then Some("it answers " + Format.Nat(status))
    else if status < 400 && wrong != "" then Some("it accepts this, and its schema does not: " + wrong)
    else if said.None? && !IsUsualRefusal(known, status) then
      Some("it answers " + Format.Nat(status) + ", which it does not say: add .AnswersOnly(" + Format.Nat(status) + ")")
    else if said.Some? && said.value.body.Some? then
      match Json.Parse(text)
      case Failure(error) => Some("the answer is not JSON: " + Json.Describe(error))
      case Success(json) =>
        (match Misfit(json, said.value.body.value) case Some(why) => Some("the answer does not follow its schema: " + why) case None => None)
    else None
  }
}
