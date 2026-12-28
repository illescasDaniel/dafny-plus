module PlusCoreTests.UrlTests {
  import Plus.Url
  import opened Std.Wrappers

  method {:test} PercentEncoding() {
    expect Url.PercentEncode("a b/ñ~.-_") == "a%20b%2F%C3%B1~.-_";
    expect Url.PercentDecode("a%20b%2f%C3%B1") == Success("a b/ñ");
    expect Url.PercentDecode("plain ñ text") == Success("plain ñ text");
    expect Url.PercentDecode("100%") == Failure(Url.InvalidEscape);
    expect Url.PercentDecode("%zz") == Failure(Url.InvalidEscape);
    expect Url.PercentDecode("%FF") == Failure(Url.InvalidText);
    var s := "¿qué? 100% & más=😀";
    expect Url.PercentDecode(Url.PercentEncode(s)) == Success(s);
  }

  method {:test} PathSegments() {
    expect Url.PathSegments("/users//a%20b/") == Success(["users", "a b"]);
    expect Url.PathSegments("/") == Success([]);
    expect Url.PathSegments("") == Success([]);
    expect Url.PathSegments("/a%2Fb") == Success(["a/b"]);
    expect Url.PathSegments("/a/%") == Failure(Url.InvalidEscape);
  }

  method {:test} Queries() {
    var parsed := Url.ParseQuery("q=a+b&lang=es&flag&x=1%2B1&&q=again");
    expect parsed == Success([("q", "a b"), ("lang", "es"), ("flag", ""), ("x", "1+1"), ("q", "again")]);
    expect Url.Parameter(parsed.value, "q") == Some("a b");
    expect Url.Parameter(parsed.value, "missing") == None;
    expect Url.ParseQuery("") == Success([]);
    expect Url.ParseQuery("a=%G1").Failure?;
    expect Url.FormatQuery([("q", "a b"), ("x", "1+1")]) == "q=a%20b&x=1%2B1";
    expect Url.ParseQuery(Url.FormatQuery([("q", "a b"), ("x", "1+1=2&3")])) == Success([("q", "a b"), ("x", "1+1=2&3")]);
  }

  method {:test} Paths() {
    expect Url.FormatPath(["users", "a b", "x/y"]) == "/users/a%20b/x%2Fy";
    expect Url.PathSegments(Url.FormatPath(["users", "a b", "x/y"])) == Success(["users", "a b", "x/y"]);
    expect Url.FormatPath([]) == "/";
  }

  // Lengths that would show quadratic time or deep recursion.
  method {:test} Long() {
    var text := seq(300_000, i requires 0 <= i => if i % 3 == 0 then 'ñ' else 'x');
    expect Url.PercentDecode(Url.PercentEncode(text)) == Success(text);
    expect Url.PercentDecode(text + "%") == Failure(Url.InvalidEscape);
    var parameters := seq(100_000, _ => ("name", "a value"));
    var parsed := Url.ParseQuery(Url.FormatQuery(parameters));
    expect parsed == Success(parameters);
    expect Url.Parameter(parsed.value, "other") == None;
    var segments := seq(100_000, _ => "a/b");
    expect Url.PathSegments(Url.FormatPath(segments)) == Success(segments);
    expect Url.ParseUrl("http://a:" + seq(1_000_000, _ => '9')) == Failure(Url.InvalidPort);
  }

  method {:test} WholeUrls() {
    var url := Url.ParseUrl("HTTPS://ana:pw@example.com:8443/a%20b/c?x=1&y=#top");
    expect url == Success(Url.Url("https", Some("ana:pw"), "example.com", Some(8443), "/a%20b/c", Some("x=1&y="), Some("top")));
    expect Url.FormatUrl(url.value) == "https://ana:pw@example.com:8443/a%20b/c?x=1&y=#top";
  }

  // In a table: the verifier would otherwise try to evaluate every one of them.
  method {:test} HostsAndPorts() {
    var hosts := [("http://[::1]:80", "[::1]", Some(80)), ("http://[::1]/", "[::1]", None), ("http://A.b:/", "a.b", None),
                  ("http://[FE80::1]", "[fe80::1]", None)];
    for i := 0 to |hosts| {
      var url := Url.ParseUrl(hosts[i].0);
      expect url.Success? && url.value.host == hosts[i].1 && url.value.port == hosts[i].2, hosts[i].0;
    }
  }

  method {:test} NotUrls() {
    var texts := [("example.com/a", Url.InvalidScheme), ("http://a:99999/", Url.InvalidPort), ("http://a:-0", Url.InvalidPort),
                  ("http:///a", Url.InvalidHost), ("http://a/b c", Url.InvalidCharacter(10)),
                  ("http://[::1]80/", Url.InvalidHost), ("http://[::1/", Url.InvalidHost),
                  ("http://a/%zz", Url.InvalidEscape), ("http://a/?x=%4", Url.InvalidEscape),
                  ("http://a/#b#c", Url.InvalidCharacter(11))];
    for i := 0 to |texts| {
      expect Url.ParseUrl(texts[i].0) == Failure(texts[i].1), texts[i].0;
    }
  }

  method {:test} NothingToEscape() {
    expect Url.PercentEncode("abc-._~XYZ019") == "abc-._~XYZ019" && Url.PercentDecode("señor +") == Success("señor +");
    expect Url.PercentDecode("%41%c3%b1€%2") == Failure(Url.InvalidEscape) && Url.PercentDecode("%41%c3%b1€") == Success("Añ€");
    expect Url.PercentDecode("%ff") == Failure(Url.InvalidText);
    expect Url.ParseQuery("a+b=c%2Bd+e") == Success([("a b", "c+d e")]);
  }
}
