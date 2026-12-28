module JsonBytesTests {
  import opened Std.BoundedInts
  import Plus.Json
  import Plus.JsonBytes
  import Plus.Utf8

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
}
