// Plus.Log: what a program did, one line for each thing, with values that programs can find again.
//
//   var log := Log.Log().With([Log.Text("service", "notes")]);
//   log.Info("note saved", [Log.Number("id", 3)]);
//   log.Error("no answer from the database", [Log.Text("why", error)]);
//
//   2026-12-31T10:45:00.250Z INFO  note saved service=notes id=3
//
// The same as lines of JSON, for the programs that collect them:   Log.Log(shape := Log.JsonLines)
//
// They go to standard error, as standard output is for the result of a program.
module Plus.Log {
  import opened Std.Wrappers
  import Clock
  import Console
  import Date
  import J = Json
  import S = Schema
  import T = Text

  datatype Level = Debug | Info | Warning | Error {
    function Rank(): nat { match this case Debug => 0 case Info => 1 case Warning => 2 case Error => 3 }

    function Name(): string { match this case Debug => "debug" case Info => "info" case Warning => "warning" case Error => "error" }
  }

  // Silent says nothing: for tests, and for whoever wants no log.
  datatype Shape = Readable | JsonLines | Silent

  // For settings:   level: Log.Level   with   Log.Levels()
  function Levels(): S.Schema<Level> { S.Choice([("debug", Debug), ("info", Info), ("warning", Warning), ("error", Error)]) }

  function Shapes(): S.Schema<Shape> { S.Choice([("readable", Readable), ("json", JsonLines), ("silent", Silent)]) }

  // ---------------------------------------------------------------- values with a name

  type Field = (string, J.Json)

  function Text(name: string, value: string): Field { (name, J.String(value)) }
  function Number(name: string, value: int): Field { (name, J.OfInt(value)) }
  function Decimal(name: string, value: int, places: nat): Field { (name, J.OfDecimal(value, places)) }
  function Flag(name: string, value: bool): Field { (name, J.Bool(value)) }

  // ---------------------------------------------------------------- the log

  // A value like others: give a part of the program its own with With, or one that says more or less.
  datatype Log = Log(least: Level := Info, shape: Shape := Readable, fields: seq<Field> := []) {
    // Also says this with each line. A name that is already there gets the new value.
    function With(more: seq<Field>): Log { this.(fields := Together(fields, more)) }

    predicate Says(level: Level) { !shape.Silent? && least.Rank() <= level.Rank() }

    // The line, without its end.
    function Line(now: Clock.Instant, level: Level, message: string, more: seq<Field> := []): string {
      var all := Together(fields, more);
      if shape.JsonLines? then J.Write(Entry(now, level, message, all))
      else T.Printable(Date.FormatUnix(now.unixMilliseconds) + " " + LevelWord(level) + " " + ReadableMessage(message) + ReadableFields(all))
    }

    method Debug(message: string, more: seq<Field> := []) { Say(Level.Debug, message, more); }
    method Info(message: string, more: seq<Field> := []) { Say(Level.Info, message, more); }
    method Warning(message: string, more: seq<Field> := []) { Say(Level.Warning, message, more); }
    method Error(message: string, more: seq<Field> := []) { Say(Level.Error, message, more); }

    // A log that cannot be written does not stop the program.
    method Say(level: Level, message: string, more: seq<Field> := []) {
      if Says(level) {
        var now := Clock.Now();
        var _ := Console.WriteErrorLine(Line(now, level, message, more));
      }
    }
  }

  function LevelWord(level: Level): string { match level case Debug => "DEBUG" case Info => "INFO " case Warning => "WARN " case Error => "ERROR" }

  // ---------------------------------------------------------------- lines of JSON

  // The names that each line has already; a field with such a name gets a _ behind it, or more when that is taken too.
  const Own := ["time", "level", "message"]

  function Entry(now: Clock.Instant, level: Level, message: string, fields: seq<Field>): J.Json {
    J.Object([("time", J.String(Date.FormatUnix(now.unixMilliseconds))), ("level", J.String(level.Name())), ("message", J.String(message))]
             + seq(|fields|, i requires 0 <= i < |fields| => (if fields[i].0 in Own then Free(fields[i].0 + "_", fields, |fields|) else fields[i].0, fields[i].1)))
  }

  function Free(name: string, fields: seq<Field>, steps: nat): string
    decreases steps
  { if steps > 0 && J.Get(fields, name).Some? then Free(name + "_", fields, steps - 1) else name }

  // ---------------------------------------------------------------- lines for people

  // In quotes when it has a =, so that no text in it passes for a value of the log.
  function ReadableMessage(message: string): string { if '=' in message then J.WriteString(message) else message }

  function ReadableFields(fields: seq<Field>): string
    decreases |fields|
  { if fields == [] then "" else " " + (if fields[0].0 != "" && AreSimple(fields[0].0) then fields[0].0 else J.WriteString(fields[0].0)) + "=" + ReadableValue(fields[0].1) + ReadableFields(fields[1..]) }

  // Without quotes where nobody can mistake it.
  function ReadableValue(value: J.Json): string {
    if value.String? && |value.text| > 0 && AreSimple(value.text) then value.text else J.Write(value)
  }

  predicate AreSimple(text: string) { forall k | 0 <= k < |text| :: IsSimple(text[k]) }
  by method {
    for i := 0 to |text|
      invariant forall k | 0 <= k < i :: IsSimple(text[k])
    { if !IsSimple(text[i]) { return false; } }
    return true;
  }

  predicate IsSimple(c: char) { !T.IsControl(c) && c != ' ' && c != '=' && c != '"' && c != '\\' }

  // ---------------------------------------------------------------- fields together

  function Together(fields: seq<Field>, more: seq<Field>): seq<Field>
    decreases |more|
  { if more == [] then fields else Together(Put(fields, more[0]), more[1..]) }

  function Put(fields: seq<Field>, field: Field): (r: seq<Field>)
    ensures J.Get(r, field.0) == Some(field.1)
    ensures forall name | name != field.0 :: J.Get(r, name) == J.Get(fields, name)
  {
    if fields == [] then [field]
    else if fields[0].0 == field.0 then
      assert ([field] + fields[1..])[1..] == fields[1..];
      [field] + fields[1..]
    else
      var rest := Put(fields[1..], field);
      assert ([fields[0]] + rest)[1..] == rest;
      [fields[0]] + rest
  }

  // ---------------------------------------------------------------- proofs

  // Whatever is in the message and the values, also text from strangers: a line is one line, and the other shape has no control characters at all,
  // which could change colours or go back over what a terminal shows.
  lemma OneLine(log: Log, now: Clock.Instant, level: Level, message: string, more: seq<Field>)
    ensures J.IsOneLine(log.Line(now, level, message, more))
    ensures !log.shape.JsonLines? ==> forall c <- log.Line(now, level, message, more) :: !T.IsControl(c)
  {
    if log.shape.JsonLines? { J.WriteIsOneLine(Entry(now, level, message, Together(log.fields, more))); }
  }

  // Whoever reads the JSON gets the values that were put in.
  lemma ReadsBack(log: Log, now: Clock.Instant, level: Level, message: string, more: seq<Field>)
    requires log.shape.JsonLines? && J.Fits(Entry(now, level, message, Together(log.fields, more)))
    ensures J.Parse(log.Line(now, level, message, more)) == Success(Entry(now, level, message, Together(log.fields, more)))
  { J.ParseWrite(Entry(now, level, message, Together(log.fields, more))); }
}
