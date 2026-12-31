module PlusTomlTests {
  import Plus.Toml
  import Plus.Json
  import S = Plus.Schema
  import Plus.Text
  import Plus.Format
  import opened Std.Wrappers

  function Read(text: string): string { match Toml.Parse(text) case Success(json) => Json.Write(json) case Failure(message) => message }

  method {:test} ReadsValues() {
    var cases := [
      ("", "{}"), ("# nothing", "{}"), ("a = 1", "{\"a\":1}"), ("a = 1\r\n\r\nb = -2 # two\r\n", "{\"a\":1,\"b\":-2}"),
      ("a = 1_000", "{\"a\":1000}"), ("a = 0xDEAD_beef", "{\"a\":3735928559}"), ("a = 0b101", "{\"a\":5}"), ("a = +0o17", "line 1: +0o17 is not a number"),
      ("a = 0.10", "{\"a\":0.10}"), ("a = 5e+2", "{\"a\":5e2}"), ("a = -1.5E-3", "{\"a\":-0.0015}"), ("a = 9223372036854775808", "{\"a\":9223372036854775808}"),
      ("a = true\nb = false", "{\"a\":true,\"b\":false}"), ("a = [1, [true], 'x',\n # more\n ]", "{\"a\":[1,[true],\"x\"]}"),
      ("a = {b = 1, c.d = 2, c.e = {}}", "{\"a\":{\"b\":1,\"c\":{\"d\":2,\"e\":{}}}}"),
      ("a = \"x\\ty\\u00E9\\\"\"", "{\"a\":\"x\\tyé\\\"\"}"), ("a = 'C:\\new'", "{\"a\":\"C:\\\\new\"}"), ("a = \"\"\"\none\n\"two\\\n   three\"\"\"\"", "{\"a\":\"one\\n\\\"twothree\\\"\"}"), ("a = '''\nit's\n'''", "{\"a\":\"it's\\n\"}"),
      ("a = 1979-05-27", "{\"a\":\"1979-05-27\"}"), ("a = 1979-05-27 07:32:00.5z", "{\"a\":\"1979-05-27T07:32:00.5Z\"}"), ("a = 07:32", "{\"a\":\"07:32:00\"}"), ("a = 1979-05-27t07:32:00-07:00", "{\"a\":\"1979-05-27T07:32:00-07:00\"}"),
      ("\"a b\".'c' = 1\n\"\" = 2", "{\"a b\":{\"c\":1},\"\":2}")];
    for i := 0 to |cases| { var got := Read(cases[i].0); expect got == cases[i].1, got; }
  }

  method {:test} ReadsTables() {
    var cases := [
      ("[a]\nb = 1\n[a.c]\nd = 2\n[e]", "{\"a\":{\"b\":1,\"c\":{\"d\":2}},\"e\":{}}"), ("[a.b]\nc = 1\n[a]\nd = 2", "{\"a\":{\"b\":{\"c\":1},\"d\":2}}"),
      ("[[a]]\nb = 1\n[a.c]\nd = 2\n[[a]]\nb = 3", "{\"a\":[{\"b\":1,\"c\":{\"d\":2}},{\"b\":3}]}"), ("[[a]]\n[[a.b]]\nc = 1\n[[a.b]]\nc = 2", "{\"a\":[{\"b\":[{\"c\":1},{\"c\":2}]}]}"),
      ("a.b = 1\na.c = 2", "{\"a\":{\"b\":1,\"c\":2}}")];
    for i := 0 to |cases| { var got := Read(cases[i].0); expect got == cases[i].1, got; }
  }

  method {:test} SaysWhatIsWrong() {
    var cases := [
      ("a = 1\na = 2", "line 2: a has a value already"), ("a = 1\n\n[a]", "line 3: a is there already"), ("[a]\n[a]", "line 2: a is there already"), ("a.b = 1\n[a]", "line 2: a is there already"), ("[a.b]\n[a]\nb.c = 1", "line 3: b has its own [ ]: its keys go there"),
      ("a = [1]\n[[a]]", "line 2: a is there already, and is no list of tables"), ("[[a]]\n[a]", "line 2: a is a list: its tables have [[ ]]"), ("a = {b = 1}\n[a.c]", "line 2: a has a value already"),
      ("a = yes", "line 1: a text needs quotes: yes"), ("a = 01", "line 1: 01 is not a number"), ("a = " + seq(1001, _ => '9'), "line 1: a number has more than 1000 digits"), ("a = " + seq(1001, _ => '9') + "z", "line 1: a number has more than 1000 digits"), ("a = 1__0", "line 1: 1__0 is not a number"), ("a = nan", "line 1: nan is no exact number, and those are the only ones here"),
      ("a = \"x", "line 1: a text has no end"), ("a = \"x\n\"", "line 1: a text goes over the end of its line: that needs \"\"\""), ("a = \"\\q\"", "line 1: \\q is not known; a \\ is written \\\\, or the text in ' '"), ("a = \"\\uD800\"", "line 1: there is no character with this number"),
      ("a = 1979-02-30", "line 1: there is no such day, or it is not written as 1979-05-27"), ("a = 1979-02-20T25:00:00", "line 1: a time is 07:32:00"), ("a = [1 2]", "line 1: expected , or ]"), ("a = {b = 1", "line 1: expected , or }"), ("a 1", "line 1: expected = after a key"), ("= 1", "line 1: expected a key"),
      ("a = 1 b = 2", "line 1: expected the end of the line"), ("a =", "line 1: expected a value"), ("[a", "line 1: expected ]"), ("a = 1 # \U{1}", "line 1: a comment has a character that is not allowed")];
    for i := 0 to |cases| { var got := Read(cases[i].0); expect got == cases[i].1, got; }
    var deep := seq(600, _ => '[');
    expect Read("a = " + deep) == "line 1: lists and tables are in each other too often";
  }

  method {:test} Writes() {
    var text := "a = 1\nb = \"x\\\"\"\n\"c d\" = [1.50, true]\n\n[e]\nf = \"\"\n\n[e.g]\n\n[[h]]\ni = 1\n\n[[h]]\n\n[h.j]\nk = [{ l = 1 }, 2]\n";
    var json :- expect Toml.Parse(text);
    expect Toml.Write(json) == Success(text);
    expect Toml.Write(Json.Object([("a", Json.Null), ("b", Json.Object([]))])) == Success("[b]\n");
    expect Toml.Write(Json.Object([("a", Json.Array([Json.Null]))])).Failure? && Toml.Write(Json.Null).Failure?;
    expect Toml.Write(Json.Object([("a", Json.Null), ("a", Json.Null)])) == Failure("a is there twice");
  }

  datatype Server = Server(host: string, port: nat, admins: seq<string>)

  function ServerSchema(): S.Schema<Server> {
    S.Object3("Server", S.Required("host", S.Strings(), from := (x: Server) => x.host), S.Default("port", S.NatsBetween(1, 65535), 8080, from := (x: Server) => x.port), S.Default("admins", S.ListOf(S.Strings()), [], from := (x: Server) => x.admins),
      make := (host, port, admins) => Server(host, port, admins))
  }

  method {:test} MakesYourDatatype() {
    expect Toml.OfText(ServerSchema(), "host = \"a\"\nadmins = [\"ana\"]\n") == Success(Server("a", 8080, ["ana"]));
    expect Toml.OfText(ServerSchema(), "port = 0") == Failure("host is missing; port must be at least 1");
    expect Toml.OfText(ServerSchema(), "port") == Failure("line 1: expected = after a key");
    expect Toml.ToText(ServerSchema(), Server("a", 1, [])) == Success("host = \"a\"\nport = 1\nadmins = []\n");
  }

  function Times(n: nat, one: string): string { Text.Join(seq(n, _ => one), "") }

  // Much of anything: no loop is a recursion, nothing takes the square of the time, and what would be in each other too often is refused.
  method {:test} TakesLongTexts() {
    var deep := Times(500, "a.") + "a";
    expect Read(deep + " = 1") != "" && Read(Times(100_000, "a.") + "a = 1") == "line 1: a key has too many parts" && Read("[" + Times(100_000, "a.") + "a]") == "line 1: a key has too many parts";
    expect Read("[" + deep + "]\n" + deep + " = [1]") == "line 2: lists and tables are in each other too often";
    expect Read("x = " + Times(400, "{" + Times(200, "a.") + "a = ") + "1") == "line 1: lists and tables are in each other too often";
    // As in the lock files of some package managers.
    var headers := seq(5_000, i requires 0 <= i < 5_000 => "[a.b" + Format.Nat(i) + "]\nx = 1\n");
    var many :- expect Toml.Parse(Text.Join(headers, ""));
    expect |many.fields| == 1 && many.fields[0].1.Object? && |many.fields[0].1.fields| == 5_000;
    expect Toml.Write(many) == Success(Text.Join(headers, "\n"));
  }
}
