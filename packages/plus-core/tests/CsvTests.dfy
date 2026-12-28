module PlusCoreTests.CsvTests {
  import Plus.Csv
  import opened Std.Wrappers

  method {:test} Reading() {
    expect Csv.Parse("") == Success([]);
    expect Csv.Parse("a,b\n1,2\n") == Success([["a", "b"], ["1", "2"]]);
    expect Csv.Parse("a,b\r\n1,\r\n") == Success([["a", "b"], ["1", ""]]);
    expect Csv.Parse("a;b", ';') == Success([["a", "b"]]);
    expect Csv.Parse("\"x, \"\"y\"\"\nz\",2") == Success([["x, \"y\"\nz", "2"]]);
    expect Csv.Parse("\"a\"\r\n\"b\"") == Success([["a"], ["b"]]);
    expect Csv.Parse("a,\"b") == Failure(Csv.UnterminatedQuote(2));
    expect Csv.Parse("\"a\"b") == Failure(Csv.CharacterAfterQuote(3));
  }

  method {:test} Writing() {
    var rows := [["id", "text"], ["1", "a,b"], ["2", "say \"hi\"\nñ 😀"], [""]];
    expect Csv.Write(rows) == "id,text\n1,\"a,b\"\n2,\"say \"\"hi\"\"\nñ 😀\"\n\n";
    expect Csv.Parse(Csv.Write(rows)) == Success(rows);
  }

  method {:test} Long() {
    var rows := seq(50_000, _ => ["one", "two, three", "\""]);
    expect Csv.Parse(Csv.Write(rows)) == Success(rows);
  }

  // Time must not grow with the number of columns that are already read.
  method {:test} Wide() {
    var row := seq(100_000, i requires 0 <= i => if i % 7 == 0 then "a, \"b\"\n" else if i % 5 == 0 then "" else "value");
    expect Csv.Parse(Csv.Write([row, row])) == Success([row, row]);
  }

  // Row by row, it is the same as all at once.
  method {:test} RowByRow() {
    var texts := ["a,b\n1,\"x\n\"\"y\"\r\n\n3", "a\n", "\n\n", "\"a\"", "a,\nb,", "a\n\"b"];
    for i := 0 to |texts| {
      var text := texts[i];
      var at, rows, failed := 0, [], false;
      while at < |text| && !failed
        invariant at <= |text|
        decreases |text| - at, !failed
      {
        match Csv.RowAt(text, at)
        case Success((row, next)) => rows, at := rows + [row], next;
        case Failure(_) => failed := true;
      }
      var all := Csv.Parse(text);
      expect if failed then all.Failure? else all == Success(rows), text;
    }
  }

  // What follows the closing quote, and quotes inside.
  method {:test} QuotedFields() {
    var good := [("\"a\"", ["a"]), ("\"\"", [""]), ("\"\",\"\"", ["", ""]), ("\"a,b\",c", ["a,b", "c"]), ("\"a\"\"\"", ["a\""]), ("\"\"\"\"", ["\""]),
                 ("\"\"\"a\"", ["\"a"]), ("\"a\r\nb\"\r\n", ["a\r\nb"]), ("x,\"y\"\n", ["x", "y"])];
    for i := 0 to |good| { expect Csv.Parse(good[i].0) == Success([good[i].1]), good[i].0; }
    var bad := ["\"", "\"a", "\"a\"b", "\"a\"\"", "\"a\" ,b", "x,\"y\"z\n"];
    for i := 0 to |bad| { expect Csv.Parse(bad[i]).Failure?, bad[i]; }
  }
}
