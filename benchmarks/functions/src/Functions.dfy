// What is measured: for each function of the packages, how to make input of size `n`, and the work to do with it. The work gives
// a number that depends on all of the result, so that nothing can be left out.
module BenchFunctions {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened BenchInputs
  import opened BenchInputsDerived
  import opened Values = Plus.Json
  import S = Plus.Schema
  import Plus.Csv
  import Plus.Date
  import Plus.Format
  import Plus.Hex
  import Plus.Parse
  import Plus.Path
  import Plus.Rows
  import Plus.Sort
  import Plus.Text
  import Plus.Url
  import Plus.Utf8
  import Plus.JsonBytes
  import Plus.Hash
  import Sql = Plus.Sql
  import T = Plus.Tables
  import Plus.Db
  import Plus.Plans
  import Plus.Http.Cookies
  import Plus.Http.Events
  import Plus.Http.Forms
  import Plus.Http.Message
  import Plus.Http.Router
  import Plus.Http.RateLimit
  import Plus.Markdown
  import Plus.Regex
  import Plus.Toml
  import Plus.Xml
  import Plus.Yaml
  import Plus.Cache
  import Plus.Clock
  import Plus.Glob
  import Plus.Log
  import Plus.Tar
  import Plus.Terminal
  import Plus.Zone

  type Work = () -> int

  // `prepare` makes the input, and is not measured. `size`: to begin with; it is then made 4 and 16 times as large.
  datatype Case = Case(name: string, unit: string, size: nat, prepare: nat -> Work)

  function Ok<A, E>(r: Result<A, E>, size: A -> int): int { if r.Success? then size(r.value) else -1 }

  const All: seq<Case> := OfText + OfValues + OfFormats + OfPrograms + OfHttp + OfDatabases

  const OfText: seq<Case> := [
    Case("Utf8.Encode", "character", 50_000, (n: nat) => var s := Prose(n); () => |Utf8.Encode(s)|),
    Case("Utf8.Encode, not ASCII", "character", 50_000, (n: nat) => var s := World(n); () => |Utf8.Encode(s)|),
    Case("Utf8.Decode", "character", 50_000, (n: nat) => var b := Utf8.Encode(Prose(n)); () => Ok(Utf8.Decode(b), (s: string) => |s|)),
    Case("Utf8.Decode, not ASCII", "character", 50_000, (n: nat) => var b := Utf8.Encode(World(n)); () => Ok(Utf8.Decode(b), (s: string) => |s|)),
    Case("Text.Split", "character", 50_000, (n: nat) => var s := Prose(n); () => |Text.Split(s, ' ')|),
    Case("Text.Lines", "character", 50_000, (n: nat) => var s := Prose(n); () => |Text.Lines(s)|),
    Case("Text.Words", "character", 50_000, (n: nat) => var s := Prose(n); () => |Text.Words(s)|),
    Case("Text.Join", "part", 10_000, (n: nat) => var p := Text.Words(Prose(6 * n)); () => |Text.Join(p, ", ")|),
    Case("Text.Replace", "character", 50_000, (n: nat) => var s := Prose(n); () => |Text.Replace(s, "proof", "test")|),
    Case("Text.Find, at the end", "character", 50_000, (n: nat) => var s := Prose(n) + "needle"; () => Text.Find(s, "needle").GetOr(0)),
    Case("Text.Count", "character", 50_000, (n: nat) => var s := Prose(n); () => Text.Count(s, 'a')),
    Case("Text.IndexOf", "character", 50_000, (n: nat) => var s := Prose(n) + "!"; () => Text.IndexOf(s, '!').GetOr(0)),
    Case("Text.ToLowerAscii", "character", 50_000, (n: nat) => var s := Prose(n); () => |Text.ToLowerAscii(s)|),
    Case("Text.Trim, of blanks", "character", 50_000, (n: nat) => var s := Text.Repeat(' ', n); () => |Text.Trim(s)|),
    Case("Csv.Parse, 5 columns", "field", 5_000, (n: nat) => var s := Csv.Write(Table(n / 5, 5)); () => Ok(Csv.Parse(s), (r: seq<seq<string>>) => |r|)),
    Case("Csv.Parse, one row", "field", 5_000, (n: nat) => var s := Csv.Write(Table(1, n)); () => Ok(Csv.Parse(s), (r: seq<seq<string>>) => |r|)),
    Case("Csv.Write, 5 columns", "field", 5_000, (n: nat) => var t := Table(n / 5, 5); () => |Csv.Write(t)|),
    Case("Csv.Write, one row", "field", 5_000, (n: nat) => var t := Table(1, n); () => |Csv.Write(t)|),
    Case("Url.PercentEncode", "character", 20_000, (n: nat) => var s := Prose(n); () => |Url.PercentEncode(s)|),
    Case("Url.PercentDecode", "character", 20_000, (n: nat) => var s := Url.PercentEncode(Prose(n)); () => Ok(Url.PercentDecode(s), (r: string) => |r|)),
    Case("Url.FormatQuery", "parameter", 2_000, (n: nat) => var p := Pairs(n); () => |Url.FormatQuery(p)|),
    Case("Url.ParseQuery", "parameter", 2_000, (n: nat) => var s := Url.FormatQuery(Pairs(n)); () => Ok(Url.ParseQuery(s), (r: seq<(string, string)>) => |r|)),
    Case("Hex.OfBytes", "byte", 50_000, (n: nat) => var b := Bytes(n); () => |Hex.OfBytes(b)|),
    Case("Hex.ToBytes", "byte", 50_000, (n: nat) => var s := Hex.OfBytes(Bytes(n)); () => Ok(Hex.ToBytes(s), (b: seq<uint8>) => |b|)),
    Case("Path.JoinAll", "component", 5_000, (n: nat) => var parts := seq(n, (i: nat) => "ab"); () => |Path.JoinAll(parts)|),
    Case("Path.Components", "part", 5_000, (n: nat) => var s := Text.Join(Text.Words(Prose(6 * n)), "/"); () => |Path.Components(s)|),
    Case("Format.Template", "place", 2_000, (n: nat) => var s := Text.Join(seq(n, (i: nat) => "Dear {name}"), ", "); () =>
      Ok(Format.Template(s, map["name" := "Ada"]), (r: string) => |r|))
  ]

  function Sum(xs: seq<int>): int { if |xs| == 0 then 0 else Sum(xs[1..]) + xs[0] } by method {
    var sum := 0;
    for i := |xs| downto 0 invariant sum == Sum(xs[i..]) { assert xs[i..][1..] == xs[i + 1..]; sum := sum + xs[i]; }
    return sum;
  }

  const OfValues: seq<Case> := [
    Case("Json.Parse, objects", "value", 1_000, (n: nat) => var s := S.ToText(S.ListOf(ItemSchema()), Items(n)); () => Ok(Values.Parse(s), (j: Values.Json) => 1)),
    Case("Json.Parse, numbers", "value", 10_000, (n: nat) => var s := Write(Array(seq(n, (i: nat) => OfInt(Mixed(i, 100_000))))); () => Ok(Values.Parse(s), (j: Values.Json) => 1)),
    Case("Json.Parse, one string", "character", 50_000, (n: nat) => var s := Write(String(Prose(n))); () => Ok(Values.Parse(s), (j: Values.Json) => 1)),
    Case("Json.Parse, texts with line breaks", "value", 5_000, (n: nat) => var s := Write(Array(seq(n, (i: nat) => String("ab\n\"cd\"")))); () => Ok(Values.Parse(s), (j: Values.Json) => 1)),
    Case("Json.Parse, small objects", "value", 5_000, (n: nat) => var s := Write(Array(seq(n, (i: nat) => Values.Object([("a", OfInt(i))])))); () => Ok(Values.Parse(s), (j: Values.Json) => 1)),
    Case("Json.Parse, one wide object", "field", 2_000, (n: nat) => var s := Write(Wide(n)); () => Ok(Values.Parse(s), (j: Values.Json) => 1)),
    Case("Json.Write, objects", "value", 1_000, (n: nat) => var j := S.ListOf(ItemSchema()).write(Items(n)); () => |Write(j)|),
    Case("Json.Write, numbers", "value", 10_000, (n: nat) => var j := Array(seq(n, (i: nat) => OfInt(Mixed(i, 100_000)))); () => |Write(j)|),
    Case("Json.Write, one string", "character", 50_000, (n: nat) => var j := String(Prose(n)); () => |Write(j)|),
    Case("Schema.OfText, items", "value", 1_000, (n: nat) => var s := S.ToText(S.ListOf(ItemSchema()), Items(n)); () => Ok(S.OfText(S.ListOf(ItemSchema()), s), (r: seq<Item>) => |r|)),
    Case("Schema.OfText of Utf8.Decode, items", "value", 1_000, (n: nat) => var b := Utf8.Encode(S.ToText(S.ListOf(ItemSchema()), Items(n))); () =>
      Ok(S.OfBytesByText(S.ListOf(ItemSchema()), b), (r: seq<Item>) => |r|)),
    Case("Schema.OfBytes, items", "value", 1_000, (n: nat) => var b := Utf8.Encode(S.ToText(S.ListOf(ItemSchema()), Items(n))); () =>
      Ok(S.OfBytes(S.ListOf(ItemSchema()), b), (r: seq<Item>) => |r|)),
    Case("JsonBytes.Parse, objects", "value", 1_000, (n: nat) => var b := Utf8.Encode(S.ToText(S.ListOf(ItemSchema()), Items(n))); () =>
      Ok(JsonBytes.Parse(b), (j: Values.Json) => 1)),
    Case("Schema.ToText, items", "value", 1_000, (n: nat) => var items := Items(n); () => |S.ToText(S.ListOf(ItemSchema()), items)|),
    Case("Schema.ToText and to bytes", "value", 1_000, (n: nat) => var items := Items(n); () => |Utf8.Encode(S.ToText(S.ListOf(ItemSchema()), items))|),
    Case("Rows.Write, items", "value", 1_000, (n: nat) => var items := Items(n); () => |Rows.Write(ItemSchema(), items)|),
    Case("Rows.Read, items", "value", 1_000, (n: nat) => var s := Rows.Write(ItemSchema(), Items(n)); () => Ok(Rows.Read(ItemSchema(), s), (r: seq<Item>) => |r|)),
    Case("Rows.Read, columns nobody needs", "column", 2_000, (n: nat) =>
      var s := Csv.Write([Text.Split("id,title,project,done,created,size", ',') + seq(n, (i: nat) => "c" + Format.Nat(i)), ["1", "a", "", "true", "2026-01-01T00:00:00Z", "3"]]); () =>
      Ok(Rows.Read(ItemSchema(), s), (r: seq<Item>) => |r|)),
    Case("Format.Int", "number", 10_000, (n: nat) => var xs := Numbers(n); () => |Text.Join(seq(|xs|, i requires 0 <= i < |xs| => Format.Int(xs[i])), "")|),
    Case("Parse.Int", "number", 10_000, (n: nat) => var xs := Numbers(n); var ts := seq(|xs|, i requires 0 <= i < |xs| => Format.Int(xs[i])); () =>
      Sum(seq(|ts|, i requires 0 <= i < |ts| => Ok(Parse.Int(ts[i]), (x: int) => x)))),
    Case("Parse.Nat, one long number", "digit", 1_000, (n: nat) => var s := Digits(n); () => Ok(Parse.Nat(s), (x: nat) => x % 1000)),
    Case("Format.Nat, one long number", "digit", 1_000, (n: nat) => var x := Parse.Nat(Digits(n)).GetOr(0); () => |Format.Nat(x)|),
    Case("Date.FormatUnix", "time", 1_000, (n: nat) => () => |Text.Join(seq(n, (i: nat) => Date.FormatUnix(1766800000000 + i * 86_400_007)), "")|),
    Case("Date.ParseUnix", "time", 1_000, (n: nat) => var ts := seq(n, (i: nat) => Date.FormatUnix(1766800000000 + i * 86_400_007)); () =>
      Sum(seq(|ts|, i requires 0 <= i < |ts| => Ok(Date.ParseUnix(ts[i]), (x: int) => x)))),
    Case("Sort.Sorted, numbers", "number", 10_000, (n: nat) => var xs := Numbers(n); () => |Sort.Sorted(xs, Sort.Numbers())|),
    Case("Sort.Sorted, texts", "text", 5_000, (n: nat) => var ts := Text.Words(Prose(6 * n)); () => |Sort.Sorted(ts, Sort.Texts())|),
    Case("Sort.Distinct", "number", 10_000, (n: nat) => var xs := Numbers(n); () => |Sort.Distinct(xs)|),
    Case("Sort.Where", "number", 10_000, (n: nat) => var xs := Numbers(n); () => |Sort.Where(xs, (x: int) => x % 2 == 0)|),
    Case("Sort.Groups, 100 groups", "number", 5_000, (n: nat) => var xs := Numbers(n); () => |Sort.Groups(xs, (x: int) => x % 100)|),
    Case("Sort.Groups, one group", "number", 5_000, (n: nat) => var xs := Numbers(n); () => |Sort.Groups(xs, (x: int) => 0)|)
  ]

  function File(n: nat): seq<uint8> { Forms.Write([Forms.TextPart("name", "Ada"), Forms.FilePart("file", "a.bin", "application/octet-stream", Bytes(n))], "x7f3a91") }

  function Routes(n: nat): seq<Router.Route<()>> {
    seq(n, (i: nat) => Router.Route(Message.GET, Router.P("/things" + Format.Nat(i) + "/{id}/parts/{part}"), (state: (), r: Message.Request, p: Router.Parameters) =>
      (state, Message.TextResponse(200, "ok"))))
  }

  function Found(pattern: string, text: string): int { Ok(Regex.Parse(pattern), (re: Regex.Regex) => |re.All(text)|) }

  // A file with many small tables, as TOML and as YAML, and a tree for XML.
  function Settings(n: nat): string { Text.Join(seq(n, (i: nat) => "[a" + Format.Nat(i) + "]\nname = \"" + Word(i) + "\"\nsize = " + Format.Nat(i) + "\n"), "") }
  function Listed(n: nat): string { Text.Join(seq(n, (i: nat) => "- name: " + Word(i) + "\n  size: " + Format.Nat(i) + "\n"), "") }
  function Tree(n: nat): Xml.Xml { Xml.Element("all", [], seq(n, (i: nat) => Xml.Element("one", [("id", Format.Nat(i))], [Xml.Text(Word(i))]))) }

  const OfFormats: seq<Case> := [
    Case("Regex.All, words", "character", 20_000, (n: nat) => var s := Prose(n); () => Found(@"\w+", s)),
    Case("Regex.All, slow elsewhere", "character", 20_000, (n: nat) => var s := Text.Repeat('a', n) + "!"; () => Found(@"(a+)+$", s)),
    Case("Regex.Parse, counted", "part", 12, (n: nat) => var s := "(a|b){1," + Format.Nat(n) + "}c"; () => Ok(Regex.Parse(s), _ => 1)),
    Case("Regex.All, without a table", "character", 2_000, (n: nat) => var s := Text.Repeat('a', n); () => Found("a.{100}b", s)),
    Case("Toml.Parse, tables of one table", "table", 1_000, (n: nat) => var s := Text.Replace(Settings(n), "[a", "[all.a"); () => Ok(Toml.Parse(s), _ => 1)),
    Case("Toml.Parse", "table", 500, (n: nat) => var s := Settings(n); () => Ok(Toml.Parse(s), _ => 1)),
    Case("Yaml.Parse", "item", 500, (n: nat) => var s := Listed(n); () => Ok(Yaml.Parse(s), _ => 1)),
    Case("Yaml.Write", "item", 500, (n: nat) => var j := Yaml.Parse(Listed(n)).GetOr(Null); () => |Yaml.Write(j)|),
    Case("Xml.Parse", "element", 500, (n: nat) => var s := Xml.Write(Tree(n)).GetOr(""); () => Ok(Xml.Parse(s), _ => 1)),
    Case("Xml.Write", "element", 500, (n: nat) => var x := Tree(n); () => Ok(Xml.Write(x), (s: string) => |s|)),
    Case("Markdown.ToHtml", "character", 10_000, (n: nat) => var s := Text.Replace(Prose(n), "a ", "*a* "); () => |Markdown.ToHtml(s)|),
    Case("Markdown.ToHtml, many [", "character", 5_000, (n: nat) => var s := Text.Repeat('[', n); () => |Markdown.ToHtml(s)|)
  ]

  function Filled(n: nat, i: nat, cache: Cache.Cache<int, int>): Cache.Cache<int, int>
    decreases n - i
  { if i >= n then cache else Filled(n, i + 1, cache.Put(i, i, 1)) }

  function Files_(n: nat): seq<Tar.Entry> { seq(n, (i: nat) => Tar.File("folder/file" + Format.Nat(i) + ".txt", Bytes(1000), 1767177900)) }

  const Summer: Zone.Zone := match Zone.OfRule("CET-1CEST,M3.5.0,M10.5.0/3") case Success(z) => z case Failure(_) => Zone.Utc

  const OfPrograms: seq<Case> := [
    Case("Log.Line, readable", "line", 500, (n: nat) => var log := Log.Log().With([Log.Text("service", "notes")]); () =>
      Sum(seq(n, (i: nat) => |log.Line(Clock.Instant(i), Log.Level.Info, "note saved", [Log.Number("id", i), Log.Text("title", "a title")])|))),
    Case("Log.Line, JSON", "line", 500, (n: nat) => var log := Log.Log(shape := Log.JsonLines).With([Log.Text("service", "notes")]); () =>
      Sum(seq(n, (i: nat) => |log.Line(Clock.Instant(i), Log.Level.Info, "note saved", [Log.Number("id", i), Log.Text("title", "a title")])|))),
    Case("Terminal.Table", "row", 200, (n: nat) => var rows := seq(n, (i: nat) => [Terminal.T(Word(i)), Terminal.T(Format.Nat(i))]); () =>
      |Terminal.Render(Terminal.Table([Terminal.Column("Name"), Terminal.Column("Size", Terminal.Right)], rows), true)|),
    Case("Glob.Matches, a long path", "character", 200, (n: nat) => var s := Text.Repeat('a', n); () => if Glob.Matches("*a*a*a*a*b", s) then 1 else 0),
    Case("Tar.Write", "file", 50, (n: nat) => var files := Files_(n); () => |Tar.Write(files)|),
    Case("Tar.Read", "file", 50, (n: nat) => var b := Tar.Write(Files_(n)); () => Ok(Tar.Read(b), (e: seq<Tar.Entry>) => |e|)),
    Case("Zone.Format", "time", 500, (n: nat) => () => Sum(seq(n, (i: nat) => |Summer.Format(1767177900000 + i * 86_400_007)|))),
    Case("Cache.Put, with room for 1000", "value", 2_000, (n: nat) => () => |Filled(n, 0, Cache.Empty(1000)).young|)
  ]

  const OfHttp: seq<Case> := [
    Case("Forms.Read, a file", "byte", 50_000, (n: nat) => var b := File(n); () => Ok(Forms.Read(Forms.ContentTypeOf("x7f3a91"), b), (p: seq<Forms.Part>) => |p|)),
    Case("Forms.Read, many fields", "field", 60, (n: nat) =>
      var b := Forms.Write(seq(n, (i: nat) => Forms.TextPart("name" + Format.Nat(i), Word(i))), "x7f3a91"); () =>
      Ok(Forms.Read(Forms.ContentTypeOf("x7f3a91"), b), (p: seq<Forms.Part>) => |p|)),
    Case("Cookies.OfText", "cookie", 500, (n: nat) => var s := Cookies.CookieHeader(Pairs(n)).1; () => |Cookies.OfText(s)|),
    Case("Events.ToText", "character", 20_000, (n: nat) => var e := Events.Event(Prose(n)); () => |Events.ToText(e)|),
    Case("Events.Reader, all at once", "event", 500, (n: nat) =>
      var b := Utf8.Encode(Text.Join(seq(n, (i: nat) => Events.ToText(Events.Event(Word(i)))), "")); () => |Events.NewReader.Feed(b).1|),
    Case("Router.Dispatch, the last route", "route", 25, (n: nat) =>
      var routes := Routes(n); var r := Message.Request(Message.GET, "/things" + Format.Nat(if n > 0 then n - 1 else 0) + "/12/parts/7", "", [], []); () =>
      Router.Dispatch(routes, (), r).1.status)
  ]


  function ValuesOf(n: nat): seq<seq<Sql.Value>> { seq(n, (i: nat) => Items_.fields.write(Item_(i))) }

  const Items_ := T.Table6("items",
    T.Col("items", "id", T.Nats()).Key().From((x: Item) => x.id),
    T.Col("items", "title", T.Texts()).From((x: Item) => x.title),
    T.Col("items", "project", T.Nullable(T.Texts())).From((x: Item) => x.project),
    T.Col("items", "done", T.Bools()).From((x: Item) => x.done),
    T.Col("items", "created", T.Ints()).From((x: Item) => x.created),
    T.Col("items", "size", T.Nats()).From((x: Item) => x.size),
    make := (id, title, project, done, created, size) => Item(id, title, project, done, created, size))

  const OfDatabases: seq<Case> := [
    Case("Tables.InsertAllStatement, as text", "row", 100, (n: nat) => var items := Items(n + 1); () => |Sql.ToText(T.InsertAllStatement(Items_, items), Sql.Postgres)|),
    Case("Tables.SelectStatement, as text", "query", 100, (n: nat) => () =>
      |Text.Join(seq(n, (i: nat) => Sql.ToText(T.SelectStatement(T.From(Items_).Where(T.Col("items", "id", T.Nats()).Is(i))), Sql.Sqlite)), "")|),
    Case("Tables.OneOf, as text", "value", 1_000, (n: nat) => var c := T.Col("items", "id", T.Nats()).OneOf(seq(n, (i: nat) => i)); () => |Sql.ToText(c.ToSql(), Sql.Postgres)|),
    Case("Db.ReadRows", "row", 1_000, (n: nat) => var rows := ValuesOf(n); () => Ok(Db.ReadRows(rows, Items_.fields.read), (r: seq<Item>) => |r|)),
    Case("RateLimit.Clients, one asks", "client", 1_000, (n: nat) =>
      var clients := RateLimit.Clients(map i: nat | 0 <= i < n :: Format.Nat(i) := 5_000_000_000_000, 0); () =>
      |clients.Ask(RateLimit.PerSecond(100), 1_000_000, "x", 1).0.paid|)
  ]
}
