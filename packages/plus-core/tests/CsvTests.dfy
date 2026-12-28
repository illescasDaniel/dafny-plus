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
}
