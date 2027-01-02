// Rate limits, compression, sessions, uploads and downloads.
module PlusSessionTests {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Plus.Http.Message
  import Plus.Http.Client
  import Plus.Http.Compression
  import Plus.Http.Cookies
  import Plus.Http.Forms
  import Plus.Http.Middleware
  import Plus.Http.RateLimit
  import Plus.Http.Router
  import Plus.Http.Server
  import Plus.Http.Sessions
  import Plus.Http.Transfer
  import Plus.Clock
  import Plus.Compress
  import Plus.Env
  import Plus.Files
  import Plus.Format
  import Plus.Path
  import Plus.Text
  import Plus.Utf8

  const Port := 18476
  const Base := "http://127.0.0.1:18476"
  const Patient := Client.Options(20_000, true)

  function Ask(headers: Headers, client: string := "10.0.0.1", verb: Method := GET, body: seq<uint8> := []): Request {
    Request(verb, "/", "", headers, body, client)
  }

  // Says what it got.
  class Echo extends Server.Handler {
    constructor () {}
    method Handle(request: Request) returns (response: Response)
      decreases *
    {
      return BytesResponse(200, request.Header("Content-Type").GetOr("text/plain"), request.body)
        .WithHeader("ETag", "\"1\"").WithHeader("X-Coding", request.Header("Content-Encoding").GetOr("none"));
    }
  }

  // ---------------------------------------------------------------- rate limits

  method {:test} TheRule() {
    var limit := RateLimit.PerSecond(2);
    expect RateLimit.CountAllowed(limit, 0, [5, 5, 5, 5]) == 2;
    var half := 500_000_000;
    expect RateLimit.CountAllowed(limit, 0, [0, 0, half - 1, half, half, 2 * half]) == 4;
    var (_, third) := RateLimit.Take(limit, 2 * half, 0);
    expect third == RateLimit.Refused(half);
    var clients := RateLimit.Clients(map[], 0);
    var (one, _) := clients.Ask(limit, 1, "a", 10);
    var (two, _) := one.Ask(limit, 1, "b", 11);       // no more place: shares one
    var (three, _) := two.Ask(limit, 1, "c", 12);
    var (_, d) := three.Ask(limit, 1, "d", 13);
    expect three.paid.Keys == {"a", ""} && d.Refused?;
    var (later, e) := three.Ask(limit, 1, "d", 3_000_000_000);
    expect e.Allowed? && later.paid.Keys == {"d"};    // the others were quiet
  }

  method {:test} WhoItIs() {
    expect RateLimit.Network("192.168.1.7") == "192.168.1.7";
    expect RateLimit.Network("2001:db8:1:2:3:4:5:6") == "2001:db8:1:2";
    expect RateLimit.Network("2001:0DB8:0001:0000::3") == "2001:db8:1:0" && RateLimit.Network("2001:db8:0001::3") == "2001:db8:1:0";
    expect RateLimit.Network("2001:db8::1") == "2001:db8:0:0" && RateLimit.Network("::1") == "0:0:0:0";
    expect RateLimit.Network("1:2::5:6:7:8") == "1:2:0:0" && RateLimit.Network("1::4:5:6:7:8") == "1:0:0:4";
    expect RateLimit.Network("1.2.3.4:5678") == "1.2.3.4" && RateLimit.Network("::ffff:1.2.3.4") == "1.2.3.4";
    expect RateLimit.Network("[2001:db8::1]:443") == "2001:db8:0:0" && RateLimit.Network("[::ffff:1.2.3.4]:80") == "1.2.3.4";
    expect RateLimit.Network("[") == "[" && RateLimit.Network("[]") == "" && RateLimit.Network("") == "" && RateLimit.Network(".:.:") == "";
    var request := Ask([("X-Forwarded-For", "6.6.6.6, 1.1.1.1"), ("x-forwarded-for", "2.2.2.2")]);
    expect RateLimit.ClientBehind(0, request) == "10.0.0.1";
    expect RateLimit.ClientBehind(1, request) == "2.2.2.2" && RateLimit.ClientBehind(2, request) == "1.1.1.1";
    expect RateLimit.ClientBehind(4, request) == "10.0.0.1";
  }

  method {:test} LimitedHandler()
    decreases *
  {
    var echo := new Echo();
    var limited := new RateLimit.Limited(RateLimit.PerHour(2), echo);
    var a := limited.Handle(Ask([]));
    var b := limited.Handle(Ask([]));
    var c := limited.Handle(Ask([]));
    var other := limited.Handle(Ask([], "10.0.0.2"));
    expect [a.status, b.status, c.status, other.status] == [200, 200, 429, 200];
    expect c.Header("Retry-After") == Some("1800"), c.Header("Retry-After").GetOr("");
  }

  // ---------------------------------------------------------------- compression

  method {:test} Codings() {
    expect Compression.Choice(None) == None;
    expect Compression.Choice(Some("gzip, deflate, br")) == Some(Compress.Brotli);
    expect Compression.Choice(Some("GZIP")) == Some(Compress.Gzip);
    expect Compression.Choice(Some("br;q=0.5, gzip;q=0.75")) == Some(Compress.Gzip);
    expect Compression.Choice(Some("br;q=0, gzip;q=0.0")) == None;
    expect Compression.Choice(Some("*")) == Some(Compress.Brotli);
    expect Compression.Choice(Some("br;q=0,*;q=0.1")) == Some(Compress.Gzip);
    expect Compression.Choice(Some("identity")) == None;
    // A list may come in several headers.
    var text := TextResponse(200, seq(5000, _ => 'a')).AddHeader("Cache-Control", "public");
    expect Compression.IsWorthIt(text, 1024) && !Compression.IsWorthIt(text.AddHeader("cache-control", "no-transform"), 1024);
    expect HeaderList([("Accept-Encoding", "identity"), ("X", "y"), ("accept-encoding", "gzip")], "Accept-Encoding") == Some("identity, gzip");
    expect HeaderList([], "X") == None;
    expect Compression.Choice(Some("br;level=9;q=0, gzip; q=0.2")) == Some(Compress.Gzip);
    var two := BytesResponse(200, "text/plain", []).AddHeader("Vary", "Accept").AddHeader("Vary", "Cookie");
    expect Compression.WithVary(two).Header("Vary") == Some("Accept, Cookie, Accept-Encoding");
    expect Compression.Choice(Some(seq(100_000, _ => ',') + "gzip")) == Some(Compress.Gzip);   // took a minute when it was quadratic
    expect Compression.Quality("0.123") == 123 && Compression.Quality("1") == 1000 && Compression.Quality("7") == 0;
  }

  method {:test} CompressedHandler()
    decreases *
  {
    var echo := new Echo();
    var unpacks := new Compression.Decompressed(echo, 5000);
    var app := new Compression.Compressed(unpacks);
    var text := seq(4000, i => (65 + i % 7) as uint8);
    var accept := ("Accept-Encoding", "gzip");
    var big := app.Handle(Ask([accept], body := text));
    expect big.Header("Content-Encoding") == Some("gzip") && |big.body| < 1000;
    expect big.Header("Vary") == Some("Accept-Encoding") && big.Header("ETag") == Some("W/\"1\"");
    var back := Compress.Decompress(big.body, Compress.Gzip, 4000);
    expect back == Success(text);

    var plain := app.Handle(Ask([], body := text));
    expect plain.body == text && plain.Header("Vary") == Some("Accept-Encoding") && plain.Header("Content-Encoding") == None;
    var small := app.Handle(Ask([accept], body := text[..100]));
    expect small.body == text[..100] && small.Header("Content-Encoding") == None;
    var picture := app.Handle(Ask([accept, ("Content-Type", "image/png")], body := text));
    expect picture.body == text;

    // And the way in: the response is what was sent, compressed again.
    var formats := [Compress.Gzip, Compress.Zlib, Compress.Brotli];
    for i := 0 to 3 {
      var packed := Compress.Compress(text, formats[i]);
      var r := app.Handle(Ask([("Content-Encoding", Compression.Coding(formats[i])), ("Content-Length", "1")], body := packed));
      expect r.status == 200 && r.body == text && r.Header("X-Coding") == Some("none");
    }
    var bomb := Compress.Compress(seq(5001, _ => 0), Compress.Gzip);
    var tooLarge := app.Handle(Ask([("Content-Encoding", "gzip")], body := bomb));
    expect tooLarge.status == 413;
    var wrong := app.Handle(Ask([("Content-Encoding", "gzip")], body := text));
    expect wrong.status == 400;
    var unknown := app.Handle(Ask([("Content-Encoding", "zip")], body := text));
    expect unknown.status == 415;
  }

  // ---------------------------------------------------------------- sessions

  method Cookie(response: Response) returns (header: (string, string)) {
    return Cookies.Jar().After(response).Header();
  }

  method {:test} SessionsBeginAndEnd() {
    var store := new Sessions.Memory();
    var sessions := new Sessions.Sessions(store);
    var nobody := sessions.Current(Ask([]));
    expect nobody == Success(None);
    var begun := sessions.Begin(Ask([]), EmptyResponse(204), "ana");
    expect begun.Success?;
    var sent := begun.value.Header("Set-Cookie").GetOr("");
    expect Text.Contains(sent, "; Secure; HttpOnly; SameSite=Lax") && !Text.Contains(sent, "ana");
    var cookie := Cookie(begun.value);
    var current := sessions.Current(Ask([cookie]));
    expect current == Success(Some("ana"));
    var changed := sessions.Change(Ask([cookie]), "ana 2");
    current := sessions.Current(Ask([cookie]));
    expect changed == Success(true) && current == Success(Some("ana 2"));

    // Another login ends the session before.
    var again := sessions.Begin(Ask([cookie]), EmptyResponse(204), "eva");
    expect again.Success?;
    current := sessions.Current(Ask([cookie]));
    expect current == Success(None);
    var second := Cookie(again.value);
    expect second != cookie;
    var ended := sessions.End(Ask([second]), EmptyResponse(204));
    expect ended.Success? && Text.Contains(ended.value.Header("Set-Cookie").GetOr(""), "Max-Age=0");
    current := sessions.Current(Ask([second]));
    expect current == Success(None);
    changed := sessions.Change(Ask([second]), "x");
    expect changed == Success(false);
  }

  method {:test} SessionsRunOut() {
    var store := new Sessions.Memory();
    var short := new Sessions.Sessions(store, Sessions.Policy(idleSeconds := 0));
    var begun := short.Begin(Ask([]), EmptyResponse(204), "ana");
    expect begun.Success?;
    var cookie := Cookie(begun.value);
    var current := short.Current(Ask([cookie]));
    expect current == Success(None);
    var policy := Sessions.Policy(idleSeconds := 100, mostSeconds := 1000);
    expect Sessions.IsAlive(policy, Sessions.Stored("", 0, 899_000), 998_999);
    expect !Sessions.IsAlive(policy, Sessions.Stored("", 0, 899_000), 999_000);
    expect !Sessions.IsAlive(policy, Sessions.Stored("", 0, 999_000), 1_000_000);
    expect Sessions.IsWorthNoting(policy, Sessions.Stored("", 0, 0), 1000) && !Sessions.IsWorthNoting(policy, Sessions.Stored("", 0, 0), 999);

    var little := new Sessions.Memory(2);             // the one that was not used goes
    var _ := little.Save("a", Sessions.Stored("a", 0, 5));
    var _ := little.Save("b", Sessions.Stored("b", 0, 1));
    var a := little.Find("a");
    expect a.Success? && a.value.Some?;
    var _ := little.Save("c", Sessions.Stored("c", 0, 6));
    a := little.Find("a");
    var b := little.Find("b");
    expect a.Success? && a.value.Some? && b == Success(None);
    var _ := little.Forget("a");
    var again := little.Renew("a", Sessions.Stored("a", 0, 7));
    expect again == Success(false);
    a := little.Find("a");
    expect a == Success(None);

    // A full store is as fast as an empty one, and keeps the sessions that are in use.
    var full := new Sessions.Memory(20_000);
    var _ := full.Save("used", Sessions.Stored("u", 0, 0));
    for i := 0 to 50_000 {
      var _ := full.Save(Format.Nat(i), Sessions.Stored("x", 0, 0));
      if i % 1000 == 0 { var _ := full.Find("used"); }
    }
    var used := full.Find("used");
    var last := full.Find("49999");
    var first := full.Find("0");
    expect used.Success? && used.value.Some? && last.Success? && last.value.Some? && first == Success(None);
  }

  method {:test} OwnPages() {
    var check := Middleware.OwnPagesOnly(["https://friend.example"]);
    var host := ("Host", "me.example");
    expect check(Ask([host], verb := POST)) == None;                     // no browser
    expect check(Ask([host, ("Origin", "https://me.example")], verb := POST)) == None;
    expect check(Ask([host, ("Origin", "https://friend.example"), ("Sec-Fetch-Site", "cross-site")], verb := POST)) == None;
    expect check(Ask([host, ("Origin", "https://evil.example")], verb := POST)).Some?;
    expect check(Ask([host, ("Origin", "https://evil.example"), ("Sec-Fetch-Site", "same-site")], verb := DELETE)).Some?;
    expect check(Ask([host, ("Origin", "https://evil.example"), ("Sec-Fetch-Site", "cross-site")])) == None;
    expect check(Ask([host, ("Sec-Fetch-Site", "same-origin")], verb := POST)) == None;
  }

  // ---------------------------------------------------------------- files

  // Says how many parts a form has, and takes more than usual at "/many".
  class Count extends Server.StreamHandler {
    constructor () {}

    method Handle(request: Request, parameters: Router.Parameters, stream: Server.Stream) returns (response: Option<Response>)
      decreases *
    {
      var told := Tell(request, stream);
      return Some(match told case Success(n) => TextResponse(200, Format.Nat(n)) case Failure(error) => Transfer.Refusal(error));
    }

    method Tell(request: Request, stream: Server.Stream) returns (r: Result<nat, Transfer.Error>)
      decreases *
    {
      var most := if request.path == "/many" then 1001 else Forms.MostFields;
      var form :- Transfer.FormReader.Open(request, stream, most);
      var n: nat := 0;
      while true
        invariant form.Valid() && fresh(form)
        decreases *
      {
        var part :- form.NextPart();
        if part.None? { return Success(n); }
        n := n + 1;
      }
    }
  }

  // Saves the files of a form, and says what it got.
  class Save extends Server.StreamHandler {
    const folder: string
    constructor (folder: string) { this.folder := folder; }

    method Handle(request: Request, parameters: Router.Parameters, stream: Server.Stream) returns (response: Option<Response>)
      decreases *
    {
      var told := Tell(request, stream);
      return Some(match told case Success(text) => TextResponse(200, text) case Failure(error) => Transfer.Refusal(error));
    }

    method Tell(request: Request, stream: Server.Stream) returns (r: Result<string, Transfer.Error>)
      decreases *
    {
      var form :- Transfer.FormReader.Open(request, stream);
      var text, n := "", 0;
      while true
        invariant form.Valid()
        invariant fresh(form)
        decreases *
      {
        var part :- form.NextPart();
        if part.None? { break; }
        text := text + part.value.name + "=";
        if part.value.name == "skipped" {
        } else if part.value.IsFile() {
          var size :- form.SaveTo(Path.Join(folder, Format.Nat(n)), 1_000_000);
          text := text + part.value.fileName.GetOr("") + ":" + Format.Nat(size);
          n := n + 1;
        } else {
          var bytes :- form.ReadAll(100);
          text := text + Utf8.Decode(bytes).GetOr("?");
        }
        text := text + ";";
      }
      var after :- form.NextPart();
      expect after.None?;
      return Success(text);
    }
  }

  class Load extends Server.StreamHandler {
    const folder: string
    constructor (folder: string) { this.folder := folder; }

    method Handle(request: Request, parameters: Router.Parameters, stream: Server.Stream) returns (response: Option<Response>)
      decreases *
    {
      var path := Path.Join(folder, if "name" in parameters then parameters["name"] else "");
      var (_, value0) := Transfer.Attachment("ñ €\n.txt");
      expect value0 == "attachment; filename=\"_ _?.txt\"; filename*=UTF-8''%C3%B1%20%E2%82%AC%3F.txt", value0;
      var (name, value) := Transfer.Attachment("a \"b\".bin");
      var r := Transfer.SendFile(stream, path, EmptyResponse(200).WithHeader(name, value));
      return match r
        case Success(_) => None
        case Failure(NotSaved(_)) => Some(NotFoundResponse())
        case Failure(_) => Some(EmptyResponse(500));
    }
  }

  class Transfers extends Server.Program<bool> {
    const folder: string
    constructor (folder: string) { this.folder := folder; }

    method Run() returns (result: bool)
      decreases *
    {
      // The file is full of beginnings of marks.
      var dashes := Utf8.Encode("\r\n--b\r\n--bou\r\n--bound-\r\n");
      var file := seq(400_000, i => if i % 3 == 0 then (i / 3 % 256) as uint8 else dashes[i % |dashes|]);
      var parts := [Forms.TextPart("title", "año"), Forms.FilePart("skipped", "no", "x/y", file),
                    Forms.FilePart("f", "año.bin", "x/y", file), Forms.FilePart("empty", "e", "x/y", []), Forms.TextPart("end", "")];
      var body := Forms.Write(parts, "bounda");
      var wanted := "title=año;skipped=;f=año.bin:400000;empty=e:0;end=;";
      var whole := Client.Send(POST, Base + "/files", [("Content-Type", Forms.ContentTypeOf("bounda"))], body, Patient);
      expect whole.Success? && whole.value.BodyText() == Success(wanted), "upload";
      var saved := Files.ReadBytes(Path.Join(folder, "0"));
      expect saved == Success(file), "saved";
      var empty := Files.ReadBytes(Path.Join(folder, "1"));
      expect empty == Success([]);

      // The same, in pieces of all sizes.
      var begun := Client.Begin(POST, Base + "/files", [("Content-Type", Forms.ContentTypeOf("b"))], Patient);
      expect begun.Success?;
      var small := Forms.Write([Forms.TextPart("title", "añ\r\n--o"), Forms.FilePart("f", "x", "x/y", dashes[..4])], "b");
      var at := 0;
      while at < |small| {
        var n := if at + 1 + at % 7 < |small| then 1 + at % 7 else |small| - at;
        var w := begun.value.Write(small[at..at + n]);
        expect w.Success?;
        at := at + n;
      }
      var answer := begun.value.Finish();
      expect answer.Success?;
      var text := answer.value.ReadAll(1000);
      expect text == Success(Utf8.Encode("title=añ\r\n--o;f=x:4;")), "pieces";

      var tooLarge := Client.Send(POST, Base + "/files", [("Content-Type", Forms.ContentTypeOf("b"))],
                                  Forms.Write([Forms.FilePart("f", "x", "x/y", seq(1_000_001, _ => 7))], "b"), Patient);
      expect tooLarge.Success? && tooLarge.value.status == 413;
      // The file from before is still there, and nothing of the new one.
      var before := Files.ReadBytes(Path.Join(folder, "0"));
      expect before == Success(dashes[..4]);
      var names := Files.List(folder);
      expect names == Success(["0", "1"]), names;
      var cut := Client.Send(POST, Base + "/files", [("Content-Type", Forms.ContentTypeOf("b"))], small[..|small| - 5], Patient);
      expect cut.Success? && cut.value.status == 400;
      var many := Forms.Write(seq(1001, _ => Forms.FilePart("f", "x", "x/y", [1, 2, 3])), "b");
      var refused := Client.Send(POST, Base + "/count", [("Content-Type", Forms.ContentTypeOf("b"))], many, Patient);
      expect refused.Success? && refused.value.status == 413, "1001 parts";
      expect refused.value.body == Utf8.Encode("Too many fields or files in one form\n");
      var taken := Client.Send(POST, Base + "/many", [("Content-Type", Forms.ContentTypeOf("b"))], many, Patient);
      expect taken.Success? && taken.value.body == Utf8.Encode("1001"), "1001 parts with a higher limit";

      var noForm := Client.Send(POST, Base + "/files", [("Content-Type", "text/plain")], small, Patient);
      expect noForm.Success? && noForm.value.status == 415;

      var _ := Files.WriteBytes(Path.Join(folder, "down"), file);
      var down := Client.Get(Base + "/files/down");
      expect down.Success? && down.value.body == file && down.value.Header("Content-Length") == Some("400000"), "download";
      expect down.value.Header("Content-Disposition") == Some("attachment; filename=\"a \\\"b\\\".bin\"");
      var head := Client.Send(HEAD, Base + "/files/down", [], [], Patient);
      expect head.Success? && head.value.body == [] && head.value.Header("Content-Length") == Some("400000");
      var missing := Client.Get(Base + "/files/none");
      expect missing.Success? && missing.value.status == 404;
      return true;
    }
  }

  method {:test} FilesBothWays()
    decreases *
  {
    var tmp := Env.Get("TMPDIR");
    var ticks := Clock.Monotonic();
    var folder := Path.Join(tmp.GetOr("/tmp"), "plus-transfer-" + Format.Nat(ticks.nanoseconds));
    var made := Files.CreateDirectory(folder);
    expect made.Success?;
    var echo := new Echo();
    var save := new Save(folder);
    var load := new Load(folder);
    var ask := new Transfers(folder);
    var count := new Count();
    var logged := new Middleware.LoggedStream(save);
    var live := [Server.Streaming(POST, "/files", logged, Some(10_000_000)), Server.Streaming(GET, "/files/{name}", load),
                 Server.Streaming(POST, "/count", count, Some(1_000_000)), Server.Streaming(POST, "/many", count, Some(1_000_000))];
    var r := Server.ServeWhile(Server.Local(Port).(maxBodyBytes := 1000), echo, ask, live);
    expect r == Success(true);
    for i := 0 to 2 { var _ := Files.Delete(Path.Join(folder, Format.Nat(i))); }
    var _ := Files.Delete(Path.Join(folder, "down"));
    var deleted := Files.Delete(folder);
    expect deleted.Success?;
  }
}
