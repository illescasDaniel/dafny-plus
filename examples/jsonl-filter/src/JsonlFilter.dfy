// jsonl-filter: keeps the JSON objects whose field KEY has the value VALUE.
//   jsonl-filter KEY VALUE < input.jsonl
// Reads standard input line by line (one JSON value per line) and prints the matching lines
// unchanged. VALUE is read as JSON when it parses (500, true, null, "text"), otherwise as a
// plain string, so `jsonl-filter level error` and `jsonl-filter status 500` both work.
// Lines that are not JSON are reported on standard error with their line number.
// Exit code: 0, 2 when some line was not JSON, 64 for wrong usage.
module JsonlFilter {
  import Plus.Console
  import Plus.Env
  import Plus.Text
  import Plus.Utf8
  import Std.Strings
  import Std.JSON.API
  import Std.JSON.Values
  import opened Std.Wrappers

  // ---------------------------------------------------------------- pure core

  // The value of the first field named `key`.
  function Field(fields: seq<(string, Values.JSON)>, key: string): (r: Option<Values.JSON>)
    ensures r.Some? ==> (key, r.value) in fields
    ensures r.None? ==> forall field <- fields :: field.0 != key
  {
    if |fields| == 0 then None
    else if fields[0].0 == key then Some(fields[0].1)
    else Field(fields[1..], key)
  }

  predicate Matches(value: Values.JSON, key: string, expected: Values.JSON) {
    value.Object? && Field(value.obj, key) == Some(expected)
  }

  function ParseJson(text: string): Option<Values.JSON> {
    API.Deserialize(Utf8.Encode(text)).ToOption()
  }

  // VALUE as given on the command line: JSON when it parses, a string otherwise.
  function ExpectedValue(argument: string): Values.JSON {
    match ParseJson(argument)
    case Some(value) => value
    case None => Values.String(argument)
  }

  datatype Verdict = Keep | Drop | Invalid

  function Judge(line: string, key: string, expected: Values.JSON): Verdict {
    if Text.Trim(line) == "" then Drop
    else
      match ParseJson(line)
      case None => Invalid
      case Some(value) => if Matches(value, key, expected) then Keep else Drop
  }

  // A kept line is a JSON object that has the field with the expected value.
  lemma KeptLinesMatch(line: string, key: string, expected: Values.JSON)
    requires Judge(line, key, expected) == Keep
    ensures exists value :: ParseJson(line) == Some(value) && value.Object? && (key, expected) in value.obj
  {
    var value := ParseJson(line).value;
    assert Matches(value, key, expected);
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
          var _ := Console.WriteErrorLine("jsonl-filter: line " + Strings.OfNat(lineNumber) + ": not JSON");
      }
    }
    if invalid > 0 {
      Env.Exit(2);
    }
  }
}
