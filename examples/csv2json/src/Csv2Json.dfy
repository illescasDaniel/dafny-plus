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

  // ---------------------------------------------------------------- shell

  method Fail(message: string)
    ensures false
  {
    var _ := Console.WriteErrorLine("csv2json: " + message);
    Env.Exit(1);
  }

  // The row at `start`, and where the next one starts.
  method ReadRow(text: string, start: nat, separator: Csv.Separator) returns (row: seq<string>, next: nat)
    requires start < |text|
    ensures start < next <= |text|
  {
    var read := Csv.RowAt(text, start, separator);
    if read.Failure? { Fail(Csv.Describe(read.error)); }
    return read.value.0, read.value.1;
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
    // Spreadsheets put a byte order mark at the start.
    var text := if "\U{FEFF}" <= input.value then input.value[1..] else input.value;
    if text == "" { return; }
    var header, next := ReadRow(text, 0, separator[0]);
    var names := set name <- header;
    if |names| < |header| { Fail("two columns have the same name"); }
    var count := 1;
    while next < |text| {
      var row;
      row, next := ReadRow(text, next, separator[0]);
      count := count + 1;
      if row == [""] && |header| > 1 { continue; }   // an empty line
      if |row| != |header| {
        Fail("row " + Format.Nat(count) + " has " + Format.Nat(|row|) + " fields, the first one has "
             + Format.Nat(|header|));
      }
      var written := Console.WriteLine(Json.Write(RowJson(header, row)));
      if written.Failure? { Env.Exit(1); }
    }
  }
}
