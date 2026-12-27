module PlusCoreTests.CsvTests {
  import Plus.Csv
  import opened Std.Wrappers

  method {:test} Reading() {
    expect Csv.Read("") == Success([]);
    expect Csv.Read("a,b\n1,2\n") == Success([["a", "b"], ["1", "2"]]);
    expect Csv.Read("a,b\r\n1,\r\n") == Success([["a", "b"], ["1", ""]]);
    expect Csv.Read("a;b", ';') == Success([["a", "b"]]);
    expect Csv.Read("\"x, \"\"y\"\"\nz\",2") == Success([["x, \"y\"\nz", "2"]]);
    expect Csv.Read("\"a\"\r\n\"b\"") == Success([["a"], ["b"]]);
    expect Csv.Read("a,\"b") == Failure(Csv.UnterminatedQuote(2));
    expect Csv.Read("\"a\"b") == Failure(Csv.CharacterAfterQuote(3));
  }

  method {:test} Writing() {
    var rows := [["id", "text"], ["1", "a,b"], ["2", "say \"hi\"\nñ 😀"], [""]];
    expect Csv.Write(rows) == "id,text\n1,\"a,b\"\n2,\"say \"\"hi\"\"\nñ 😀\"\n\n";
    expect Csv.Read(Csv.Write(rows)) == Success(rows);
  }

  method {:test} Long() {
    var rows := seq(50_000, _ => ["one", "two, three", "\""]);
    expect Csv.Read(Csv.Write(rows)) == Success(rows);
  }
}
