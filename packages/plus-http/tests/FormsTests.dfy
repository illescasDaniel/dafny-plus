module PlusFormsTests {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Plus.Http.Message
  import opened Plus.Http.Forms
  import Plus.Http.Cookies
  import Plus.Http.Events
  import Plus.Http.Origins
  import Plus.Text
  import Plus.Utf8

  function Post(contentType: string, body: string): Request {
    Request(POST, "/", "", [("Content-Type", contentType)], Utf8.Encode(body))
  }

  method {:test} WhatABrowserSends() {
    var request := Post("multipart/form-data; boundary=----WebKitFormBoundaryX",
      "------WebKitFormBoundaryX\r\nContent-Disposition: form-data; name=\"title\"\r\n\r\nañil\r\n"
      + "------WebKitFormBoundaryX\r\nContent-Disposition: form-data; name=\"photo\"; filename=\"a \\\"b\\\";c.png\"\r\n"
      + "Content-Type: image/png\r\n\r\n\r\n--\r\n\r\n"
      + "------WebKitFormBoundaryX\r\nContent-Disposition: form-data; name=\"none\"; filename=\"\"\r\n"
      + "Content-Type: application/octet-stream\r\n\r\n\r\n"
      + "------WebKitFormBoundaryX--\r\n");
    var r := FieldsOf(request);
    expect r.Success?, "not read";
    var parts := r.value;
    expect |parts| == 3;
    expect TextOf(parts, "title") == Some("añil");
    expect TextOf(parts, "photo") == None;
    expect FileOf(parts, "photo") == Some(Part("photo", Some("a \"b\";c.png"), "image/png", Utf8.Encode("\r\n--\r\n")));
    expect FileOf(parts, "none") == None;
    expect FileOf(parts, "title") == None;
  }

  method {:test} SimpleForms() {
    var r := FieldsOf(Post("application/x-www-form-urlencoded; charset=utf-8", "a=1&b=x+y%26&a=2"));
    expect r == Success([TextPart("a", "1"), TextPart("b", "x y&"), TextPart("a", "2")]);
    expect |PartsNamed(r.value, "a")| == 2;
  }

  method {:test} NoForms() {
    expect FieldsOf(Post("application/json", "{}")) == Failure(NotAForm);
    expect FieldsOf(Post("multipart/form-data", "")) == Failure(NotAForm);
    expect FieldsOf(Post("multipart/form-data; boundary=x", "")) == Failure(Malformed);
    expect FieldsOf(Post("multipart/form-data; boundary=x", "--x\r\n\r\nno end")) == Failure(Malformed);
    expect FieldsOf(Post("multipart/form-data; boundary=x", "--x\r\n\r\nno name\r\n--x--")) == Failure(WrongHeader);
    expect FieldsOf(Post("multipart/form-data; boundary=x", "--xy\r\n\r\nno\r\n--x--")) == Failure(Malformed);
    var many := Write(seq(1001, _ => TextPart("a", "")), "x");
    expect Read(ContentTypeOf("x"), many) == Failure(TooManyFields);
  }

  method {:test} WrittenAndRead() {
    var bytes := seq(3000, i => (i * 7 % 256) as uint8);
    var parts := [TextPart("na\"me\\", "línea\r\n--b"), FilePart("f", "año \\ \"1\".bin", "application/x-any", bytes)];
    expect Read(ContentTypeOf("b0b0"), Write(parts, "b0b0")) == Success(parts);
    // Nobody adds a header by the name of a file.
    var evil := Read(ContentTypeOf("b"), Write([FilePart("f", "a\r\nX: y", "t\r\nZ: 1", [])], "b"));
    expect evil == Success([Part("f", Some("a??X: y"), "t??Z: 1", [])]);
  }

  method {:test} HeaderParameters() {
    expect Parameter("form-data; Name = \"a\"; x=1", "name") == Some("a");
    expect Parameter("form-data; name=plain ; x", "name") == Some("plain");
    expect Parameter("form-data; x; y=2", "y") == Some("2");
    expect Parameter("form-data; a=\"; name=no\"; name=yes", "name") == Some("yes");
    expect Parameter("form-data", "name") == None;
    expect Parameter("form-data; name", "name") == None;
    expect Parameter("f; name=\"C:\\dir\\f.txt\"", "name") == Some("C:\\dir\\f.txt");
    expect Parameter("f; name=\"open", "name") == Some("open");
  }

  method {:test} CookiesThereAndBack() {
    var response := Cookies.SetCookie(EmptyResponse(204), Cookies.Cookie("id", "a b;c=\"ñ\"").For(60));
    var again := Cookies.SetCookie(response, Cookies.Cookie("other", "2"));
    expect |HeaderValues(again.headers, "Set-Cookie")| == 2;
    var jar := Cookies.Remembered(again, map[]);
    expect jar == map["id" := "a b;c=\"ñ\"", "other" := "2"];
    var header := Cookies.CookieHeader([("id", jar["id"]), ("other", jar["other"])]);
    var request := Request(GET, "/", "", [header], []);
    expect Cookies.CookieValue(request, "id") == Some("a b;c=\"ñ\"");
    expect Cookies.CookieValue(request, "other") == Some("2");
    expect Cookies.CookieValue(request, "Other") == None;
    expect Cookies.All(Request(GET, "/", "", [("Cookie", "a=1; b=\"2\";c ;d=%zz")], [])) == [("a", "1"), ("b", "2"), ("d", "%zz")];
    var gone := Cookies.Remembered(Cookies.ForgetCookie(EmptyResponse(204), Cookies.Cookie("id", "")), jar);
    expect gone == map["other" := "2"];
    // Nothing in a cookie ends its header or adds an attribute.
    var evil := Cookies.ToText(Cookies.Cookie("a\r\nb", "1; Domain=x").(path := "/; Domain=evil"));
    expect '\r' !in evil && '\n' !in evil && !Text.Contains(evil, "; Domain");
  }

  method {:test} EventsThereAndBack() {
    var sent := [Events.Event("one\ntwo\n", "note", "7"), Events.Event(""), Events.Event("ñ: x")];
    var bytes := Events.RetryAfter(3000) + Events.ToBytes(sent[0]) + Events.Alive + Events.ToBytes(sent[1]) + Events.ToBytes(sent[2]);
    var (whole, all) := Events.NewReader.Feed(bytes);
    // An id holds until the next one.
    expect all == [sent[0], sent[1].(id := "7"), sent[2].(id := "7")];
    expect whole.retry == Some(3000);
    var reader, one: seq<Events.Event> := Events.NewReader, [];
    for i := 0 to |bytes| {
      var (next, more) := reader.Feed([bytes[i]]);
      reader, one := next, one + more;
    }
    expect one == all && reader == whole;
    var (_, windows) := Events.NewReader.Feed(Utf8.Encode("event: a\r\ndata:x\r\ndata\r\n\r\nevent: b\r\n\r\ndata: last"));
    expect windows == [Events.Event("x\n", "a")];
  }

  function From(headers: Headers): Request { Request(GET, "/", "", headers, []) }

  method {:test} WhoMayOpenASocket() {
    expect Origins.IsWelcome(From([]), []);
    expect Origins.IsWelcome(From([("Origin", "https://a.example"), ("Host", "a.example")]), []);
    expect !Origins.IsWelcome(From([("Origin", "https://b.example"), ("Host", "a.example")]), []);
    expect Origins.IsWelcome(From([("Origin", "https://b.example"), ("Host", "a.example")]), ["https://b.example"]);
    expect !Origins.IsWelcome(From([("Origin", "null"), ("Host", "a.example")]), []);
    expect Origins.IsWelcome(From([("Origin", "null")]), ["*"]);
  }
}
