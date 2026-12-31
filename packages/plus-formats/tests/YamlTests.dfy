module PlusYamlTests {
  import Plus.Yaml
  import Plus.Json
  import S = Plus.Schema
  import Plus.Text
  import opened Std.Wrappers

  function Read(text: string): string { match Yaml.Parse(text) case Success(json) => Json.Write(json) case Failure(message) => message }

  method {:test} ReadsValues() {
    var cases := [
      ("", "null"), ("# nothing\n", "null"), ("a", "\"a\""), ("~", "null"), ("true", "true"), ("yes", "\"yes\""), ("no", "\"no\""), ("12", "12"), ("0x1F", "31"), ("0o17", "15"), ("017", "17"), ("-1.50e3", "-150e1"), ("1.2.3", "\"1.2.3\""), ("2026-12-31", "\"2026-12-31\""),
      ("a: 1", "{\"a\":1}"), ("a: 1\nb: two words # not this\nc:\n", "{\"a\":1,\"b\":\"two words\",\"c\":null}"), ("a:\n  b:\n    c: 1\n  d: 2", "{\"a\":{\"b\":{\"c\":1},\"d\":2}}"),
      ("- 1\n- a: 1\n  b: 2\n- - x\n  - y\n-\n", "[1,{\"a\":1,\"b\":2},[\"x\",\"y\"],null]"), ("a:\n- 1\n- 2\nb: 3", "{\"a\":[1,2],\"b\":3}"),
      ("{a: 1, \"b\": [x, 'it''s', ], c}", "{\"a\":1,\"b\":[\"x\",\"it's\"],\"c\":null}"), ("a: \"x\\ty\\u00e9\\\n  z\"", "{\"a\":\"x\\tyéz\"}"), ("a: one\n  two\n\n  three", "{\"a\":\"one two\\nthree\"}"),
      ("a: |\n  one\n    two\n\nb: >\n  one\n  two\n\n  three\n", "{\"a\":\"one\\n  two\\n\",\"b\":\"one two\\nthree\\n\"}"), ("a: |-\n  one\n", "{\"a\":\"one\"}"), ("a: |+\n  one\n\n", "{\"a\":\"one\\n\\n\"}"),
      ("url: http://a.b/c#d", "{\"url\":\"http://a.b/c#d\"}"), ("? a\n: 1", "{\"a\":1}"), ("1: a", "{\"1\":\"a\"}"), ("--- 1\n...\n", "1"), ("!!str 12", "\"12\""), ("%YAML 1.2\n---\na: 1", "{\"a\":1}"),
      ("a: \"\\ud83d\\ude00 \\U0001F600\"", "{\"a\":\"\U{1F600} \U{1F600}\"}"), ("[!!int \"12\", !!float '1.5', !!bool \"true\", !!null \"\"]", "[12,1.5,true,null]")];
    for i := 0 to |cases| { var got := Read(cases[i].0); expect got == cases[i].1, cases[i].0 + " => " + got; }
  }

  method {:test} NamesStandForValues() {
    expect Read("a: &x {b: 1}\nc: *x") == "{\"a\":{\"b\":1},\"c\":{\"b\":1}}";
    expect Read("base: &x {b: 1, c: 2}\nd:\n  <<: *x\n  c: 3") == "{\"base\":{\"b\":1,\"c\":2},\"d\":{\"c\":3,\"b\":1}}", Read("base: &x {b: 1, c: 2}\nd:\n  <<: *x\n  c: 3");
    expect Read("a: *x") == "line 1: there is no &x before this", Read("a: *x");
    expect Read("base: &x {b: 1, c: 2}\nd: {<<: *x, c: 3, \"<<\": 4}") == "{\"base\":{\"b\":1,\"c\":2},\"d\":{\"c\":3,\"<<\":4,\"b\":1}}", Read("base: &x {b: 1, c: 2}\nd: {<<: *x, c: 3, \"<<\": 4}");
    expect Read("d: {<<: 1}") == "line 1: << needs a table, or a list of them";
    // It is the characters that count, also when the name is a key.
    var long := "a: &a " + seq(20_000, _ => 'x') + "\nb:\n";
    expect Read(long + Text.Join(seq(1000, _ => "- *a\n"), "")) == "line 65: the names with * stand for too much", Read(long + Text.Join(seq(1000, _ => "- *a\n"), ""));
    expect Read(long + Text.Join(seq(1000, _ => "- *a : 1\n"), "")) != "" && Yaml.Parse(long + Text.Join(seq(1000, _ => "- *a : 1\n"), "")).Failure?;
    // Nine lines that stand for a thousand million values.
    var bomb := "a: &a [x,x,x,x,x,x,x,x,x,x]\nb: &b [*a,*a,*a,*a,*a,*a,*a,*a,*a,*a]\nc: &c [*b,*b,*b,*b,*b,*b,*b,*b,*b,*b]\nd: &d [*c,*c,*c,*c,*c,*c,*c,*c,*c,*c]\ne: &e [*d,*d,*d,*d,*d,*d,*d,*d,*d,*d]\nf: &f [*e,*e,*e,*e,*e,*e,*e,*e,*e,*e]\ng: [*f,*f,*f,*f,*f,*f,*f,*f,*f,*f]";
    expect Read(bomb) == "line 6: the names with * stand for too much", Read(bomb);
  }

  method {:test} SaysWhatIsWrong() {
    var cases := [
      ("a: 1\na: 2", "line 2: a is there twice"), ("a: 1\n b: 2", "line 2: a table begins in a line of its own; a text with a : needs quotes"), ("a:\n\t- 1", "line 2: a line is indented with spaces, not with tabs"), ("a: [1, 2", "line 1: expected , or ]"), ("a: {b: 1", "line 1: expected , or }"),
      ("a: \"x", "line 1: a text has no end"), ("a: 1\nb", "line 2: expected key: value"), ("a: b: c", "line 1: a table begins in a line of its own; a text with a : needs quotes"), ("a: \"\\q\"", "line 1: \\q is not known; a \\ is written \\\\, or the text in ' '"),
      ("[a, b]: 1", "line 1: a key is a list or a table, and here it has to be a text"), ("a: !!int x", "line 1: this is not what its tag says, !!int"), ("a: !mine 1", "line 1: the tag !mine is not known"), ("a: 1\n---\nb: 2", "there are 2 documents, and only one was expected"), ("a: .nan", "line 1: .nan is no exact number, and those are the only ones here")];
    for i := 0 to |cases| { var got := Read(cases[i].0); expect got == cases[i].1, cases[i].0 + " => " + got; }
    var deep := seq(300, _ => '[');
    expect Read(deep) == "line 1: lists and tables are in each other too often";
  }

  method {:test} ReadsAllDocuments() {
    var all :- expect Yaml.ParseAll("a: 1\n---\nb: 2\n---\n");
    expect |all| == 3 && Json.Write(all[1]) == "{\"b\":2}" && all[2] == Json.Null;
    var none :- expect Yaml.ParseAll("");
    expect none == [];
  }

  method {:test} Writes() {
    var text := "a: 1\nb: two words\n\"c d:\": [\"1\"]\n";
    var all := Json.Object([("name", Json.String("Ana")), ("old", Json.String("yes")), ("number", Json.String("12")), ("empty", Json.Array([])), ("text", Json.String("one\n  two\n")),
      ("items", Json.Array([Json.Object([("a", Json.Null), ("b", Json.Bool(true))]), Json.Array([Json.Number(1, 0)]), Json.String("# no")]))]);
    var written := Yaml.Write(all);
    expect written == "name: Ana\nold: \"yes\"\nnumber: \"12\"\nempty: []\ntext: |\n  one\n    two\nitems:\n  - a: null\n    b: true\n  - - 1\n  - \"# no\"\n", written;
    expect Yaml.Parse(written) == Success(all);
    var texts := ["", " ", "a: b", "- a", "null", "~", "a #b", "a#b", "x\n", "\n", "\n\n", "a\n\n\nb\n\n", " a\nb", "\t", "é", "\U{1F600}", "\U{7}", "\"", "'", "%", "a:", "---", "0x1", "1e3", "*a", "&a", "!a", "[", "a\r\nb", "\U{2028}", "\U{FEFF}"];
    for i := 0 to |texts| {
      var one := Json.Object([(texts[i], Json.Array([Json.String(texts[i])]))]);
      expect Yaml.Parse(Yaml.Write(one)) == Success(one), Yaml.Write(one);
    }
  }

  datatype Server = Server(host: string, port: nat, admins: seq<string>)

  function ServerSchema(): S.Schema<Server> {
    S.Object3("Server", S.Required("host", S.Strings(), from := (x: Server) => x.host), S.Default("port", S.NatsBetween(1, 65535), 8080, from := (x: Server) => x.port), S.Default("admins", S.ListOf(S.Strings()), [], from := (x: Server) => x.admins),
      make := (host, port, admins) => Server(host, port, admins))
  }

  method {:test} MakesYourDatatype() {
    expect Yaml.OfText(ServerSchema(), "host: a\nadmins: [ana]\n") == Success(Server("a", 8080, ["ana"]));
    expect Yaml.OfText(ServerSchema(), "port: 0") == Failure("host is missing; port must be at least 1");
    expect Yaml.ToText(ServerSchema(), Server("a", 1, [])) == "host: a\nport: 1\nadmins: []\n";
  }

  // Names are texts as they are written, and a name with & for a key stands for its value.
  method {:test} ReadsOddKeys() {
    var cases := [("&x 8080: web\nport: *x\n", "{\"8080\":\"web\",\"port\":8080}"), ("&x \"8080\": web\nport: *x\n", "{\"8080\":\"web\",\"port\":\"8080\"}"), ("&x !!str 8080: web\nport: *x\n", "{\"8080\":\"web\",\"port\":\"8080\"}"),
                  ("&x true: 1\na: *x", "{\"true\":1,\"a\":true}"), ("? 0x10\n: 1\n", "{\"0x10\":1}"), ("0x10: 1", "{\"0x10\":1}"), ("[0x10: 1, ? 1.0 : 2, ? ~]", "[{\"0x10\":1},{\"1.0\":2},{\"~\":null}]"), ("{0x10: 1}", "{\"0x10\":1}"),
                  ("? ~ # a\n: 1", "{\"~\":1}"), ("?\nb: 1", "{\"\":null,\"b\":1}"), ("? \n: 1", "{\"\":1}"), ("? a b\n: 1", "{\"a b\":1}"), ("[: 1]", "[{\"\":1}]"), ("? &x 7\n: *x", "{\"7\":7}"),
                  ("! [1]", "[1]"), ("! {a: 1}", "{\"a\":1}"), ("a: ! 12", "{\"a\":\"12\"}"), ("!\n- 1", "[1]"), ("[! [1], ! 1, !]", "[[1],\"1\",\"\"]")];
    for i := 0 to |cases| {
      var got := Yaml.Parse(cases[i].0);
      expect got.Success?, cases[i].0 + " => " + got.error;
      expect Json.Write(got.value) == cases[i].1, cases[i].0 + " => " + Json.Write(got.value);
    }
    var wrong := [("[a]: 1\n", "line 1: a key is a list"), ("a: 1\n[a]: 1\n", "line 2: a key is a list"), ("? [a]\n: 1", "line 1: a key is a list"), ("!!str [1]", "line 1: this is not a text"), ("a: 1\rb: [\r", "line 2: "), ("a: b: c", "line 1: a table begins")];
    for i := 0 to |wrong| {
      var got := Yaml.Parse(wrong[i].0);
      expect got.Failure? && Text.StartsWith(got.error, wrong[i].1), wrong[i].0 + " => " + if got.Failure? then got.error else "read";
    }
    expect Yaml.ParseAll(">-\n\n \n---\n") == Success([Json.String(""), Json.Null]);
  }

  // Long texts and long lines: no loop is a recursion.
  method {:test} TakesLongTexts() {
    var parts := [" ", "[", "{a: ", "- ", "- a\n", "\n", "#", "a ", "'", "\"", "&a ", "? ", "|\n a\n", "\t", "9", "---\n"];
    for i := 0 to |parts| {
      var many := Text.Join(seq(100_000, _ => parts[i]), "");
      var alone := Yaml.ParseAll(many);
      var below := Yaml.ParseAll("a:\n" + many + "b: 2\n");
      expect alone.Success? || Text.StartsWith(alone.error, "line ");
      expect below.Success? || Text.StartsWith(below.error, "line ");
    }
  }
}
