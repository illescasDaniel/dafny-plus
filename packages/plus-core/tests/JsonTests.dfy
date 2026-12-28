module PlusCoreTests.JsonTests {
  import Plus.Json
  import opened Std.Wrappers

  method {:test} Reading() {
    expect Json.Parse(" null ") == Success(Json.Null);
    expect Json.Parse("[true,false]") == Success(Json.Array([Json.Bool(true), Json.Bool(false)]));
    expect Json.Parse("{ \"a\" : [ ] , \"b\":{}}") == Success(Json.Object([("a", Json.Array([])), ("b", Json.Object([]))]));
    expect Json.Parse("[1, -0, 12.50, -3e2, 1E-2]") == Success(Json.Array([
      Json.Number(1, 0), Json.Number(0, 0), Json.Number(1250, -2), Json.Number(-3, 2), Json.Number(1, -2)]));
  }

  method {:test} Strings() {
    expect Json.Parse("\"a\\n\\t\\\"\\\\\\/\\u00f1ñ\"") == Success(Json.String("a\n\t\"\\/ññ"));
    expect Json.Parse("\"\\ud83d\\ude00\"") == Success(Json.String("😀"));
    expect Json.Parse("\"\\ud83d\"") == Failure(Json.InvalidEscape(1));     // half a pair
    expect Json.Parse("\"\\ude00\\ud83d\"") == Failure(Json.InvalidEscape(1));
    expect Json.Parse("\"\\x\"") == Failure(Json.InvalidEscape(1));
    expect Json.Parse("\"\\u12\"") == Failure(Json.InvalidEscape(1));
    expect Json.Parse("\"a\nb\"") == Failure(Json.UnexpectedCharacter(2));   // control characters must be escaped
    expect Json.Parse("\"a") == Failure(Json.UnexpectedEnd);
    expect Json.Parse("\"a\\") == Failure(Json.UnexpectedEnd);
  }

  method {:test} NotJson() {
    var texts := ["", "nul", "01", "-", "1.", ".5", "1e", "+1", "[1,]", "[1 2]", "{\"a\"}", "{\"a\":1,}", "{a:1}", "[", "{",
                  "1 2", "'a'", "NaN", "[1}", "tru", "-01", "1.e1", "{\"a\":}", "]"];
    for i := 0 to |texts| {
      expect Json.Parse(texts[i]).Failure?, texts[i];
    }
  }

  method {:test} Writing() {
    var json := Json.Object([("a", Json.Array([Json.OfInt(-1), Json.Null])), ("b\n", Json.String("\"\\\t\r")),
                             ("c", Json.Number(1250, -2)), ("d", Json.Number(-5, -3)), ("e", Json.Number(7, 30))]);
    expect Json.Write(json) == "{\"a\":[-1,null],\"b\\n\":\"\\\"\\\\\\t\\r\",\"c\":12.50,\"d\":-0.005,\"e\":7e30}";
    expect Json.Parse(Json.Write(json)) == Success(json);
    expect Json.Write(Json.String([1 as char, 31 as char])) == "\"\\u0001\\u001f\"";
    expect Json.Write(Json.Array([])) == "[]" && Json.Write(Json.Object([])) == "{}";
  }

  method {:test} Depth() {
    var limit := Json.MaxDepth;
    var deepest := seq(limit, _ => '[') + seq(limit, _ => ']');
    var json := Json.Parse(deepest);
    expect json.Success? && Json.Write(json.value) == deepest;
    expect Json.Parse("[" + deepest + "]") == Failure(Json.TooDeep(limit));
    expect Json.Parse(seq(1_000_000, _ => '[')) == Failure(Json.TooDeep(limit));
  }

  // Lengths that would show quadratic time or deep recursion.
  method {:test} Long() {
    var items := Json.Array(seq(100_000, i => Json.OfInt(i)));
    expect Json.Parse(Json.Write(items)) == Success(items);
    var text := Json.String(seq(300_000, i requires 0 <= i => if i % 3 == 0 then '\n' else 'x'));
    expect Json.Parse(Json.Write(text)) == Success(text);
    var fields := Json.Object(seq(50_000, _ => ("name", Json.Null)));
    expect Json.Parse(Json.Write(fields)) == Success(fields);
  }

  method {:test} LongNumbers() {
    var longest := seq(Json.MaxDigits, _ => '7');
    var json := Json.Parse(longest);
    expect json.Success? && Json.Write(json.value) == longest;
    expect Json.Parse("[" + longest + "7]") == Failure(Json.TooLong(1));
    expect Json.Parse(seq(1_000_000, _ => '7')) == Failure(Json.TooLong(0));
    expect Json.Parse("0." + longest + "7") == Failure(Json.TooLong(2));
    expect Json.Parse("1e" + longest + "7") == Failure(Json.TooLong(2));
  }

  method {:test} Decimals() {
    var cents := Json.AsDecimal(2);
    expect cents(Json.Number(125, -1)) == Success(1250);
    expect cents(Json.OfInt(3)) == Success(300);
    expect cents(Json.Number(1, -3)) == Failure(Json.WrongKind([], Json.DecimalKind(2)));
    expect cents(Json.Null) == Failure(Json.WrongKind([], Json.DecimalKind(2)));
    expect Json.Encode(Json.Decimals(2), -1250) == "-12.50";
    expect Json.Decode(Json.Decimals(2), "-12.50") == Success(-1250);
    expect Json.Simplest(Json.Number(500, 0)) == Json.Simplest(Json.Number(5000, -1)) == Json.Number(5, 2);
    expect Json.Simplest(Json.Number(0, -2)) == Json.Number(0, 0);
    expect Json.Simplest(Json.Number(-120, 0)) == Json.Number(-12, 1);
    expect Json.AsObject(Json.Object([("a", Json.Null)])) == Success([("a", Json.Null)]);
  }

  method {:test} Numbers() {
    expect Json.AsInt(Json.Number(1250, -1)) == Success(125);
    expect Json.AsInt(Json.Number(12, 2)) == Success(1200);
    expect Json.AsInt(Json.Number(125, -1)) == Failure(Json.WrongKind([], Json.IntegerKind));
    expect Json.AsInt(Json.Number(0, 999999999)) == Success(0);
    expect Json.AsInt(Json.Number(1, 999999999)) == Failure(Json.OutOfRange([]));
    expect Json.AsNat(Json.OfInt(-1)) == Failure(Json.OutOfRange([]));
  }

  // ---- a datatype with its codec

  datatype User = User(name: string, age: nat, nick: Option<string>, tags: seq<string>)

  function EncodeUser(user: User): Json.Json {
    Json.Object([("name", Json.String(user.name)), ("age", Json.OfInt(user.age)),
                 ("nick", Json.EncodeOption(user.nick, Json.Strings().encode)),
                 ("tags", Json.EncodeItems(user.tags, Json.Strings().encode))])
  }

  function DecodeUser(json: Json.Json): Result<User, Json.Error> {
    var name :- Json.Field(json, "name", Json.AsString);
    var age :- Json.Field(json, "age", Json.AsNat);
    var nick :- Json.OptionalField(json, "nick", Json.AsString);
    var tags :- Json.Field(json, "tags", (tags: Json.Json) => Json.AsList(tags, Json.AsString));
    Success(User(name, age, nick, tags))
  }

  function Users(): Json.Codec<User> {
    Json.Codec(EncodeUser, DecodeUser)
  }

  // Every user written as JSON is read back unchanged.
  lemma UsersAreCorrect()
    ensures Json.Correct(Users())
  {
    forall user: User ensures DecodeUser(EncodeUser(user)) == Success(user) {
      var json := EncodeUser(user);
      var fields := json.fields;
      assert fields[1..][0] == fields[1] && fields[2..][0] == fields[2] && fields[3..][0] == fields[3];
      assert fields[1..][1..] == fields[2..] && fields[2..][1..] == fields[3..];
      assert Json.Get(fields, "name") == Some(fields[0].1);
      assert Json.Get(fields, "age") == Json.Get(fields[1..], "age") == Some(fields[1].1);
      assert Json.Get(fields, "nick") == Json.Get(fields[1..], "nick") == Json.Get(fields[2..], "nick") == Some(fields[2].1);
      assert Json.Get(fields, "tags") == Json.Get(fields[1..], "tags") == Json.Get(fields[2..], "tags")
          == Json.Get(fields[3..], "tags") == Some(fields[3].1);
      Json.DecodeItemsOfEncode(Json.Strings(), user.tags, 0);
      assert user.tags[..0] == [];
    }
  }

  // So text written by Encode is always read back, unless the age has more digits than Parse accepts.
  lemma UsersSurvive(user: User)
    requires Json.HasFewDigits(user.age)
    ensures Json.Decode(Users(), Json.Encode(Users(), user)) == Success(user)
  {
    UsersAreCorrect();
    assert Json.HasFewDigits(0);
    Json.DecodeEncode(Users(), user);
  }

  method {:test} Typed() {
    var ana := User("Ana", 30, None, ["a", "b"]);
    expect Json.Encode(Users(), ana) == "{\"name\":\"Ana\",\"age\":30,\"nick\":null,\"tags\":[\"a\",\"b\"]}";
    expect Json.Decode(Users(), Json.Encode(Users(), ana)) == Success(ana);
    var several := Json.ListOf(Users());
    var two := [ana, User("Eva", 0, Some("e"), [])];
    expect Json.Decode(several, Json.Encode(several, two)) == Success(two);

    var wrong := Json.Decode(several, "[{\"name\":\"x\",\"age\":1,\"tags\":[\"a\",5]}]");
    expect wrong == Failure(Json.WrongKind([Json.Index(0), Json.Key("tags"), Json.Index(1)], Json.StringKind));
    expect Json.Describe(wrong.error) == "[0].tags[1] must be a string";
    var missing := Json.Decode(Users(), "{\"name\":\"x\"}");
    expect missing == Failure(Json.Missing([Json.Key("age")]));
    expect Json.Describe(missing.error) == "age is missing";
    expect Json.Decode(Users(), "{") == Failure(Json.UnexpectedEnd);
  }

  // Strings with escapes at their start, at their end and next to each other, and the same mistakes in them as ever.
  method {:test} EscapesEverywhere() {
    var good := [("\"\\n\"", "\n"), ("\"a\\\"\"", "a\""), ("\"\\\\\\/b\\t\\r\"", "\\/b\t\r"),
                 ("\"\\u00e9x\\uD83D\\uDE00\\b\\f \"", "éx😀" + [8 as char, 12 as char, ' '])];
    for i := 0 to |good| {
      var r := Json.Parse(good[i].0);
      expect r == Success(Json.String(good[i].1)), good[i].0;
    }
    var bad := ["\"a\\", "\"a\\n", "\"\\x\"", "\"\\ud800\"", "\"\\n\n\"", "\"\\u12\""];
    for i := 0 to |bad| {
      var r := Json.Parse(bad[i]);
      expect r.Failure?, bad[i];
    }
    var long := seq(100_000, i requires 0 <= i => if i % 3 == 0 then '\n' else 'x');
    expect Json.Parse(Json.Write(Json.String(long))) == Success(Json.String(long));
  }
}
