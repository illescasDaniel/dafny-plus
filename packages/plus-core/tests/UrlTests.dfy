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

  method {:test} WholeUrls() {
    var url := Url.ParseUrl("HTTPS://ana:pw@example.com:8443/a%20b/c?x=1&y=#top");
    expect url == Success(Url.Url("https", Some("ana:pw"), "example.com", Some(8443), "/a%20b/c", Some("x=1&y="), Some("top")));
    expect Url.FormatUrl(url.value) == "https://ana:pw@example.com:8443/a%20b/c?x=1&y=#top";
    expect Url.ParseUrl("http://[::1]:80").Success?;
    expect Url.ParseUrl("http://[::1]:80").value.host == "[::1]";
    expect Url.ParseUrl("example.com/a") == Failure(Url.InvalidScheme);
    expect Url.ParseUrl("http://a:99999/") == Failure(Url.InvalidPort);
    expect Url.ParseUrl("http:///a") == Failure(Url.InvalidHost);
    expect Url.ParseUrl("http://a/b c") == Failure(Url.InvalidCharacter(10));
  }
}
