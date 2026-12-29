// jsonl-filter: keeps the JSON objects whose field KEY has the value VALUE.
//   jsonl-filter KEY VALUE < input.jsonl
// Reads standard input line by line (one JSON value per line) and prints the matching lines
// unchanged. The input is UTF-8; bytes that are not come out as U+FFFD. VALUE is read as JSON when it parses (500, true, null, "text"), otherwise as a
// plain string, so `jsonl-filter level error` and `jsonl-filter status 500` both work.
// Lines that are not JSON are reported on standard error with their line number.
// Exit code: 0, 2 when some line was not JSON, 64 for wrong usage.
module JsonlFilter {
  import Plus.Console
  import Plus.Env
  import Plus.Format
  import Plus.Json
  import Plus.Text
  import opened Std.Wrappers

  // ---------------------------------------------------------------- pure core

  // Numbers are compared by value: 500, 500.0 and 5e2 are the same. The fields of an object can be in any order.
  predicate Same(a: Json.Json, b: Json.Json)
    decreases a
  {
    match (a, b)
    case (Array(xs), Array(ys)) => |xs| == |ys| && forall i | 0 <= i < |xs| :: Same(xs[i], ys[i])
    case (Object(some), Object(others)) =>
      |some| == |others|
      && (forall field <- some :: var other := Json.Get(others, field.0); other.Some? && Same(field.1, other.value))
      && forall field <- others :: Json.Get(some, field.0).Some?   // a name can be there twice
    case _ => Json.Simplest(a) == Json.Simplest(b)
  }

  predicate Matches(value: Json.Json, key: string, expected: Json.Json) {
    value.Object? && var found := Json.Get(value.fields, key); found.Some? && Same(found.value, expected)
  }

  // VALUE as given on the command line: JSON when it parses, a string otherwise.
  function ExpectedValue(argument: string): Json.Json {
    match Json.Parse(argument)
    case Success(value) => value
    case Failure(_) => Json.String(argument)
  }

  datatype Verdict = Keep | Drop | Invalid

  function Judge(line: string, key: string, expected: Json.Json): Verdict {
    if Text.Trim(line) == "" then Drop
    else
      match Json.Parse(line)
      case Failure(_) => Invalid
      case Success(value) => if Matches(value, key, expected) then Keep else Drop
  }

  // A kept line is a JSON object that has the field with the expected value.
  lemma KeptLinesMatch(line: string, key: string, expected: Json.Json)
    requires Judge(line, key, expected) == Keep
    ensures exists value, found :: Json.Parse(line) == Success(value) && value.Object? && (key, found) in value.fields
                                   && Same(found, expected)
  {
    var value := Json.Parse(line).value;
    assert Matches(value, key, expected) && (key, Json.Get(value.fields, key).value) in value.fields;
  }

  // ---------------------------------------------------------------- shell

  method Main()
    decreases *
  {
    var arguments := Env.Args();
    if |arguments| != 2 {
      var _ := Console.WriteErrorLine("usage: jsonl-filter KEY VALUE < input.jsonl");
      Env.Exit(64);
    }
    var key, expected := arguments[0], ExpectedValue(arguments[1]);

    var lineNumber, invalid := 0, 0;
    while true
      decreases *
    {
      var read := Console.ReadLine();
      if read.Failure? {
        var _ := Console.WriteErrorLine("jsonl-filter: cannot read standard input");
        Env.Exit(1);
      }
      if read.value.None? { break; }
      var line := read.value.value;
      lineNumber := lineNumber + 1;
      match Judge(line, key, expected) {
        case Keep =>
          var written := Console.WriteLine(line);
          if written.Failure? { Env.Exit(1); }   // for example: the reader of our output went away
        case Drop =>
        case Invalid =>
          invalid := invalid + 1;
          var _ := Console.WriteErrorLine("jsonl-filter: line " + Format.Nat(lineNumber) + ": not JSON");
      }
    }
    if invalid > 0 {
      Env.Exit(2);
    }
  }
}
