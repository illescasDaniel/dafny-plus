// csv2json: turns CSV into JSON, one object per line, with the first row as field names.
//   csv2json [SEPARATOR] < table.csv
// All values stay strings. Exit code: 0, 1 when the input is not a table, 64 for wrong usage.
module Csv2Json {
  import Plus.Console
  import Plus.Csv
  import Plus.Env
  import Plus.Format
  import Plus.Json
  import opened Std.Wrappers

  // ---------------------------------------------------------------- pure core

  function RowJson(header: seq<string>, row: seq<string>): (json: Json.Json)
    requires |row| == |header|
    ensures json.Object? && |json.fields| == |header|
    ensures forall i | 0 <= i < |header| :: json.fields[i] == (header[i], Json.String(row[i]))
  {
    Json.Object(seq(|header|, i requires 0 <= i < |header| => (header[i], Json.String(row[i]))))
  }

  function DescribeCsvError(error: Csv.Error): string {
    match error
    case UnterminatedQuote(position) => "the quote at position " + Format.Nat(position) + " is not closed"
    case CharacterAfterQuote(position) => "unexpected text after the quote at position " + Format.Nat(position)
  }

  // ---------------------------------------------------------------- shell

  method Fail(message: string)
    ensures false
  {
    var _ := Console.WriteErrorLine("csv2json: " + message);
    Env.Exit(1);
  }

  method Main() {
    var arguments := Env.Args();
    var separator := if |arguments| == 0 then "," else arguments[0];
    if |arguments| > 1 || |separator| != 1 || separator[0] in "\"\r\n" {
      var _ := Console.WriteErrorLine("usage: csv2json [SEPARATOR] < table.csv");
      Env.Exit(64);
    }
    var input := Console.ReadAll();
    if input.Failure? { Fail("cannot read standard input as UTF-8 text"); }
    var rows := Csv.Read(input.value, separator[0]);
    if rows.Failure? { Fail(DescribeCsvError(rows.error)); }
    if |rows.value| == 0 { return; }
    for i := 1 to |rows.value| {
      var header, row := rows.value[0], rows.value[i];
      if |row| != |header| {
        Fail("row " + Format.Nat(i + 1) + " has " + Format.Nat(|row|) + " fields, the first one has "
             + Format.Nat(|header|));
      }
      var written := Console.WriteLine(Json.Write(RowJson(header, row)));
      if written.Failure? { Env.Exit(1); }
    }
  }
}
