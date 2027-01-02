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
    expect evil == Success([Part("f", Some("a\r\nX: y"), "t??Z: 1", [])]);
    expect !Text.Contains(Utf8.DecodeAll(Write([FilePart("f", "a\r\nX: y", "t", [])], "b")), "\r\nX");
    // As browsers do, and what they read.
    expect Text.Contains(Utf8.DecodeAll(Write([TextPart("a\"b\\", "")], "b")), "name=\"a%22b\\\"\r\n");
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
    expect Parameter("f; name=\"C:\\new\\\"; x=1", "name") == Some("C:\\new\\");
    expect Parameter("f; name=\"C:\\new\\\"", "name") == Some("C:\\new\\");
  }

  // Spaces and tabs after a boundary, and the escapes of browsers.
  method {:test} OtherWriters() {
    var r := FieldsOf(Post("multipart/form-data; boundary=x",
      "--x \t\r\nContent-Disposition: form-data; name=\"ñ %22q%22\"\r\n\r\n1\r\n--x \r\n"
      + "Content-Disposition: form-data; name=\"f\"; filename=\"a%22b%0D%0A 100%25.txt\"\r\n\r\n\r\n--x-- \r\n"));
    expect r == Success([TextPart("ñ \"q\"", "1"), Part("f", Some("a\"b\r\n 100%25.txt"), "text/plain", [])]), r;
  }

  method {:test} CookiesThereAndBack() {
    var response := Cookies.SetCookie(EmptyResponse(204), Cookies.Cookie("id", "a b;c=\"ñ\"").For(60));
    var again := Cookies.SetCookie(response, Cookies.Cookie("other", "2"));
    expect |HeaderValues(again.headers, "Set-Cookie")| == 2;
    var jar := Cookies.Jar().After(again);
    expect jar.Value("id") == Some("a b;c=\"ñ\"") && jar.Value("other") == Some("2") && jar.Value("x") == None;
    expect jar.Header() == Cookies.CookieHeader([("id", "a b;c=\"ñ\""), ("other", "2")]);
    var header := Cookies.CookieHeader([("id", "a b;c=\"ñ\""), ("other", "2")]);
    var request := Request(GET, "/", "", [header], []);
    expect Cookies.CookieValue(request, "id") == Some("a b;c=\"ñ\"");
    expect Cookies.CookieValue(request, "other") == Some("2");
    expect Cookies.CookieValue(request, "Other") == None;
    expect Cookies.All(Request(GET, "/", "", [("Cookie", "a=1; b=\"2\";c ;d=%zz")], [])) == [("a", "1"), ("b", "2"), ("d", "%zz")];
    var gone := jar.After(Cookies.ForgetCookie(EmptyResponse(204), Cookies.Cookie("id", "")));
    expect gone == Cookies.Jar([("other", "2")]);
    // Cookies of other servers go back as they came.
    var foreign := Cookies.Jar().After(Response(200, [("Set-Cookie", "sid=abc/def+g==; Path=/"), ("Set-Cookie", "t=%41%2B"),
                                                      ("Set-Cookie", "no cookie"), ("Set-Cookie", "sid=\"2\"")], []));
    expect foreign.Header() == ("Cookie", "t=%41%2B; sid=\"2\"") && foreign.Value("t") == Some("A+");
    // Another way to write a name is another name.
    expect Cookies.CookieValue(Request(GET, "/", "", [("Cookie", "__Host%2Dsession=evil; %5F_Host-session=evil; __Host-session=good")], []),
                               "__Host-session") == Some("good");
    expect Cookies.All(Request(GET, "/", "", [("Cookie", "a%3Ab=1; a:b=2; a%3ab=3")], [])) == [("a:b", "1"), ("a:b", "2"), ("a%3ab", "3")];
    // How servers forget a cookie.
    var forgets := ["a=; Expires=Thu, 01 Jan 1970 00:00:00 GMT", "a=; expires=Thu, 01-Jan-1970 00:00:01 GMT; path=/", "a=x; Max-Age=-1", "a=x; max-age = 0",
                    "a=; Max-Age=00; Expires=Fri, 01 Jan 2100 00:00:00 GMT"];
    for i := 0 to |forgets| { expect Cookies.Jar([("a", "1")]).With(forgets[i]) == Cookies.Jar([]), forgets[i]; }
    var keeps := ["a=2", "a=2; Max-Age=10; Expires=Thu, 01 Jan 1970 00:00:00 GMT", "a=2; Max-Age=", "a=2; Expires=Fri, 01 Jan 2100 00:00:00 GMT", "a=2; Max-Age"];
    for i := 0 to |keeps| { expect Cookies.Jar([("a", "1")]).With(keeps[i]) == Cookies.Jar([("a", "2")]), keeps[i]; }
    expect Text.Contains(Cookies.ToText(Cookies.Cookie("a", "1", secure := false, sameSite := Cookies.Always)), "; Secure");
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
    // The id changes with the end of its event: what was cut off comes again.
    var (cut, before) := Events.NewReader.Feed(Utf8.Encode("id: 5\ndata: 1\n\nid: 6\ndata: unfinis"));
    expect before == [Events.Event("1", id := "5")] && cut.id == "5";
    var (quiet, _) := cut.Feed(Utf8.Encode("hed\n\nid: 7\n\nid: 8\0\n\n"));
    expect quiet.id == "7";
    var (_, marked) := Events.NewReader.Feed([0xEF, 0xBB, 0xBF] + Utf8.Encode("data: a") + [0xFF] + Utf8.Encode("b\n\n"));
    expect marked == [Events.Event("a\U{FFFD}b")];
    var small := Events.NewReader.(most := 10);
    var (fits, none) := small.Feed(Utf8.Encode("data: 1234"));
    expect !fits.tooLong && none == [];
    var (full, still) := fits.Feed([65]);
    expect full.tooLong && still == [];
    var (_, after) := full.Feed(Utf8.Encode("\ndata: x\n\n"));
    expect after == [];
    var (many, _) := small.Feed(Utf8.Encode("data: 1234\ndata: 1234\ndata"));
    expect many.tooLong;
  }

  // Each of these took between a second and a minute when it was quadratic.
  method {:test} LargeAndHostile() {
    var head := Utf8.Encode("Content-Disposition: form-data; name=\"a\"") + seq(8000, _ => 10);
    var form := Forms.Joined(seq(127, _ => Forms.Piece(head, [])), "x");
    var fields := Forms.Read("multipart/form-data; boundary=x", form);
    expect fields.Success? && |fields.value| == 127 && fields.value[5].name == "a";
    expect Forms.Read("application/x-www-form-urlencoded", seq(1_000_000, _ => 38)) == Failure(Forms.TooManyFields);
    expect Cookies.CookieValue(Request(GET, "/", "", [("Cookie", seq(100_000, _ => ';') + "a=1")], []), "a") == Some("1");
    var reader, piece := Events.NewReader, seq(16_384, _ => 65);
    for i := 0 to 400 {
      var (next, events) := reader.Feed(piece);
      reader := next;
      expect events == [];
    }
    expect |reader.rest| == 400 * 16_384 && !reader.tooLong;
    expect |Events.ToText(Events.Event(seq(200_000, _ => '\n')))| == 200_001 * 7 + 1;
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
  // The first place, looked for one byte after the other.
  method Plain(s: seq<uint8>, pattern: seq<uint8>, start: nat) returns (r: Option<nat>) {
    var k := start;
    while k + |pattern| <= |s|
      decreases |s| - k
    {
      if s[k..k + |pattern|] == pattern { return Some(k); }
      k := k + 1;
    }
    return None;
  }

  // Long inputs are searched in steps of more than one byte: nothing may be stepped over.
  method {:test} FindInLongBodies() {
    var mark := Mark("----------------------------9f2c41");
    var ofTheMark := seq(5000, i => mark[(i * 7 + i / 11) % |mark|]);
    var mixed := seq(5000, i => ((i * i + 3 * i) % 251) as uint8);
    var dashes: seq<uint8> := seq(5000, _ => 45);
    var grounds := [ofTheMark, mixed, dashes];
    var places := [0, 1, 39, 40, 41, 2000, 2001, 4095, 5000 - |mark| - 1, 5000 - |mark|];
    for g := 0 to |grounds| {
      var ground := grounds[g];
      expect |ground| == 5000;
      var without := Find(ground, mark, 0);
      var plain := Plain(ground, mark, 0);
      expect without == plain;
      for p := 0 to |places| {
        var at := places[p];
        expect at + |mark| <= |ground|;
        var s := ground[..at] + mark + ground[at + |mark|..];
        var starts := [0, at, at + 1];
        for i := 0 to |starts| {
          var start := starts[i];
          if start <= |s| {
            var found := Find(s, mark, start);
            var wanted := Plain(s, mark, start);
            expect found == wanted, "a mark in a long body";
          }
        }
        // Almost the mark: one byte is other.
        var near := s[at := 10][at + |mark| - 1 := 10];
        var other := Find(near, mark, 0);
        var expected := Plain(near, mark, 0);
        expect other == expected;
      }
    }
    // Short patterns take the other loop.
    var short: seq<uint8> := [45, 45, 1];
    var body := dashes + [1] + dashes;
    var one := Find(body, short, 0);
    expect one == Some(4998);
  }
}
