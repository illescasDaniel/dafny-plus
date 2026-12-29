// Plus.Plain: values as plain text, as they are in an address, in a table or on a command line: 12, high, 2026-01-31T09:05:00Z.
// One schema of Plus.Schema serves them all, so names, limits and defaults are written once. Pure and verified.
//
//   Pairs(FilterSchema(), filter)   what Plus.Url.FormatQuery takes, and Plus.Rest.QueryOf reads
module Plus.Plain {
  import opened Std.Wrappers
  import opened Values = Json
  import S = Schema
  import Format
  import Parse_ = Parse
  import Text

  // ---------------------------------------------------------------- one value

  // More digits than any number of 1000 bits needs: reading takes quadratic time.
  const MaxDigits := 310

  // The JSON that is meant. A text that fits the shape in no way stays a text, and the schema says what is wrong with it.
  // A date is its first moment, in UTC. Lists and objects are JSON in the text as well.
  function JsonOf(shape: S.Shape, text: string): Json {
    match shape
    case IntShape(_, _) =>
      (if |text| > MaxDigits then String(text)
       else match Parse_.Int(text) case Success(n) => OfInt(n) case Failure(_) => String(text))
    case DecimalShape(_) =>
      (if |text| > MaxDigits then String(text)
       else match Values.Parse(WithoutZeros(text)) case Success(Number(m, e)) => Number(m, e) case _ => String(text))
    case BoolShape => if text == "true" then Bool(true) else if text == "false" then Bool(false) else String(text)
    case StringShape(_, _, format) => String(if format == "date-time" && |text| == 10 then text + "T00:00:00Z" else text)
    case OptionShape(inner) => if text == "" && IsNeverEmpty(inner) then Null else JsonOf(inner, text)
    case ListShape(_, _) => OrText(Values.Parse(text), text)
    case ObjectShape(_, _) => OrText(Values.Parse(text), text)
    case UnionShape(_, _, _) => OrText(Values.Parse(text), text)
    case _ => String(text)
  }

  // No value of it is the empty text, which can stand for None then.
  predicate IsNeverEmpty(shape: S.Shape) {
    match shape
    case StringShape(_, _, format) => format == "date-time"
    case _ => shape.IntShape? || shape.DecimalShape? || shape.BoolShape?
  }

  // 007.50 is a number in a table, as 007 is, and not in JSON. White space around it is none in both.
  function WithoutZeros(text: string): string {
    if text == "" || Values.IsSpace(text[0]) || Values.IsSpace(text[|text| - 1]) then ""
    else if text[0] == '-' then "-" + SkipZeros(text[1..])
    else SkipZeros(text)
  }

  function SkipZeros(text: string): string {
    if |text| > 1 && text[0] == '0' && '0' <= text[1] <= '9' then SkipZeros(text[1..]) else text
  }

  function OrText(json: Result<Json, Values.Error>, text: string): Json {
    match json case Success(json) => json case Failure(_) => String(text)
  }

  function TextOf(json: Json): string {
    match json
    case Null => ""
    case String(text) => text
    case Number(n, exponent) => if exponent == 0 then Format.Int(n) else Values.Write(json)
    case _ => Values.Write(json)
  }

  function Read<T>(schema: S.Schema<T>, text: string): Result<T, S.Fault> {
    match schema.read(JsonOf(schema.shape, text))
    case Success(x) => Success(x)
    case Failure(problems) => Failure(if problems == [] then S.Rejected("is not valid") else problems[0].fault)
  }

  function Write<T>(schema: S.Schema<T>, x: T): string { TextOf(schema.write(x)) }

  // A value of its own, and not a list or an object.
  predicate IsSimple(shape: S.Shape) {
    match shape
    case ListShape(_, _) => false
    case ObjectShape(_, _) => false
    case UnionShape(_, _, _) => false
    case OptionShape(inner) => IsSimple(inner)
    case _ => true
  }

  // ---------------------------------------------------------------- the fields of an object

  function Properties(shape: S.Shape): seq<S.Property> { if shape.ObjectShape? then shape.properties else [] }

  // The fields as names and texts. What is null or left out is not there, and a list is there once for each item.
  function Pairs<T>(schema: S.Schema<T>, x: T): seq<(string, string)>
    requires schema.shape.ObjectShape?
  {
    var json := schema.write(x);
    if json.Object? then PairsOf(json.fields) else []
  }

  function PairsOf(fields: seq<(string, Json)>): seq<(string, string)> {
    if |fields| == 0 then []
    else
      (match fields[0].1
       case Null => []
       case Array(items) => seq(|items|, i requires 0 <= i < |items| => (fields[0].0, TextOf(items[i])))
       case json => [(fields[0].0, TextOf(json))]) + PairsOf(fields[1..])
  }

  // ---------------------------------------------------------------- lemmas

  // Whether the text of this value means the same again.
  predicate IsKept(shape: S.Shape, json: Json) { JsonOf(shape, TextOf(json)) == json }

  lemma TextsAreKept(text: string, shortest: nat, longest: Option<nat>, names: seq<string>)
    ensures IsKept(S.StringShape(shortest, longest, ""), String(text)) && IsKept(S.ChoiceShape(names), String(text))
  {}

  lemma NoneIsKept(inner: S.Shape)
    requires IsNeverEmpty(inner)
    ensures IsKept(S.OptionShape(inner), Null)
  {}

  lemma BoolsAreKept(b: bool)
    ensures IsKept(S.BoolShape, Bool(b))
  {
    assert Values.Write(Bool(b)) == if b then "true" else "false";
  }

  lemma IntsAreKept(n: int, low: Option<int>, high: Option<int>)
    requires |Format.Int(n)| <= MaxDigits
    ensures IsKept(S.IntShape(low, high), OfInt(n))
  {
    Format.ParseInt(n);
  }
}
