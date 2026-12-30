module JsonBytesTests {
  import opened Std.BoundedInts
  import Plus.Json
  import Plus.JsonBytes
  import Plus.Utf8
  import opened Std.Wrappers

  // It is proved that these are the same: here the compiled code is asked, with characters of one to four bytes at every place of its buffers.
  method {:test} SameAsText() {
    var chars := ['a', 'ñ', '\n', '€', '\U{0}', '😀', '"', '\\', '\U{7F}', '\U{80}', ' ', '/', '\U{FFFF}'];
    var mixed := seq(20_000, i requires 0 <= i => chars[(i * i / 7 + i) % |chars|]);
    var plain := seq(20_000, i requires 0 <= i => (i % 26 + 97) as char);
    var values := [
      Json.Null, Json.Bool(true), Json.Bool(false), Json.Number(0, 0), Json.Number(-125, -2), Json.Number(12345678901234567890, 3),
      Json.String(""), Json.String("ñ"), Json.String(mixed), Json.String(plain), Json.Array([]), Json.Object([]),
      Json.Array([Json.Array([Json.Null]), Json.Object([("a\"\n", Json.String("x")), ("", Json.Array([Json.Number(1, 0), Json.Bool(true)]))])]),
      Json.Array(seq(3000, i => Json.Object([("n", Json.Number(i, 0)), ("ñ", Json.String("a text"))])))];
    for i := 0 to |values| {
      expect JsonBytes.Write(values[i]) == Utf8.Encode(Json.Write(values[i]));
      expect JsonBytes.WriteLine(values[i]) == Utf8.Encode(Json.Write(values[i]) + "\n");
    }
  }

  // Parse is proved to be Decode and then Json.Parse, errors and their places included: here the compiled code is asked.
  method Same(bytes: seq<uint8>) {
    var fast, slow := JsonBytes.Parse(bytes), JsonBytes.ParseText(bytes);
    expect fast == slow, Utf8.DecodeAll(bytes);
  }

  method {:test} ReadsAsTheTextDoes() {
    var texts := [
      "null", " true ", "false", "0", "-0", "-12.50", "1e3", "1E-2", "-1.5e+2", "12345678901234567890123", "0.000000000000000000001",
      "123456789012345678", "1234567890123456789", "12345678901234567890", "0.12345678901234567890", "1e400", "1e-400", "1e4000",
      "\"\"", "\"a\"", "\"ñ€😀\"", "\"\\n\\t\\\"\\\\\\/\\b\\f\\r\"", "\"\\u0041\\u00f1\\u20AC\"", "\"\\ud83d\\ude00\"", "\"año \\u00f1 😀 \\n fin\"",
      "[]", "[ ]", "[1,2,3]", " [ 1 , \"a\" , null , [ ] , { } ] ", "{}", "{ }", "{\"a\":1}", " { \"a\" : 1 , \"ñ\" : [ true ] , \"a\" : { } } ",
      "{\"\\u0061\":1,\"\":2}", "[[[[[[[[[[1]]]]]]]]]]", "{\"a\":{\"b\":{\"c\":[{\"d\":\"e\"}]}}}",
      // not JSON: every error has its place
      "", " ", "nul", "nulll", "tru", "falsy", "-", "01", "1.", ".5", "1e", "1e+", "+1", "--1", "1 2", "\"", "\"abc", "\"\\x\"", "\"\\u12\"",
      "\"\\ud83d\"", "\"\\ud83dx\"", "\"\\ude00\"", "\"\\ud83d\\u0041\"", "\"a\nb\"", "\"tab\tin\"", "[", "[1", "[1,", "[1,]", "[,1]", "[1 2]", "]",
      "{", "{\"a\"", "{\"a\":", "{\"a\":1", "{\"a\":1,", "{\"a\":1,}", "{a:1}", "{\"a\" 1}", "{\"a\":1 \"b\":2}", "{1:2}", "}",
      "ñ", "[\"ñ\", ñ]", "{\"é\":é}", "[1] x", "{} {}", "\U{A0} 1"];
    for i := 0 to |texts| { Same(Utf8.Encode(texts[i])); }
    // What a program writes, with characters of one to four bytes, and deep.
    var chars := ['a', 'ñ', '\n', '€', '\U{0}', '😀', '"', '\\', '\U{7F}', '\U{80}', ' ', '/', '\U{FFFF}'];
    var mixed := seq(5000, i requires 0 <= i => chars[(i * i / 7 + i) % |chars|]);
    var deep := Json.Number(1, 0);
    for i := 0 to 600 { deep := if i % 2 == 0 then Json.Array([deep]) else Json.Object([("k", deep)]); }   // deeper than Json.MaxDepth
    var values := [
      Json.String(mixed), Json.Number(-125, -2), Json.Number(5, 3), Json.Number(12345678901234567890, -30), deep,
      Json.Array(seq(3000, i => Json.Object([("n", Json.Number(i, 0)), ("ñ", Json.String("año")), ("d", Json.Number(-i, -2))])))];
    for i := 0 to |values| { Same(JsonBytes.Write(values[i])); }
  }

  // Bytes that are no text, and text that ends in the middle of a character.
  method {:test} NotText() {
    var bytes: seq<seq<uint8>> := [
      [0xFF], [0x22, 0xC3, 0x22], [0x22, 0xC3], [0x5B, 0x31, 0x2C, 0x80, 0x5D], [0x22, 0xED, 0xA0, 0x80, 0x22], [0x31, 0xC0, 0x80],
      [0x7B, 0x22, 0xE2, 0x82, 0x22, 0x3A, 0x31, 0x7D], [0x6E, 0x75, 0x6C, 0x6C, 0xF0, 0x9F]];
    for i := 0 to |bytes| {
      Same(bytes[i]);
      expect JsonBytes.Parse(bytes[i]).Failure? && JsonBytes.Parse(bytes[i]).error.NotText?, i;
    }
    expect JsonBytes.Parse([0x31, 0xFF]) == Failure(JsonBytes.NotText(Utf8.InvalidSequence(1)));
    expect JsonBytes.Parse([0x5B, 0x5D, 0x78]) == Failure(JsonBytes.NotJson(Json.UnexpectedCharacter(2)));
    expect JsonBytes.Parse([0x22, 0xC3, 0xB1, 0x22, 0x78]) == Failure(JsonBytes.NotJson(Json.UnexpectedCharacter(3)));   // a place in the text
  }
}
