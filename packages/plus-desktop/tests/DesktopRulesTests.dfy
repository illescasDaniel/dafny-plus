module DesktopRulesTests {
  import opened Std.Wrappers
  import opened Plus.DesktopRules
  import opened Plus.Http.Message
  import Plus.Http.Handling
  import Plus.Json
  import Plus.Text

  const Own := "app://localhost"

  method {:test} KnowsOrigins() {
    expect OriginOf("https://a.com:8443/x?y#z") == "https://a.com:8443";
    expect OriginOf("http://a.com?y") == "http://a.com" && OriginOf("http://a.com") == "http://a.com";
    expect OriginOf("about:blank") == "" && OriginOf("") == "";
    expect IsFrom("app://localhost/a", Own) && IsFrom(Own, Own) && IsFrom("app://localhost?a", Own) && IsFrom("app://localhost#a", Own);
    var strangers := ["app://localhost.evil.org/", "app://localhost@evil.org/", "app://localhost:80/", "app://localhos", "App://localhost/", ""];
    for i := 0 to |strangers| { expect !IsFrom(strangers[i], Own), strangers[i]; }
    expect !IsFrom("anything", "");
  }

  method {:test} KnowsStrangers() {
    var from := (headers: Headers) => Request(GET, "/", "", headers, []);
    var own := [[], [("Origin", Own)], [("referer", Own + "/a?b")], [("Referer", Own)], [("Sec-Fetch-Site", "same-origin"), ("Origin", Own)], [("Sec-Fetch-Site", "none")]];
    for i := 0 to |own| { expect IsOwn(from(own[i]), Own), i; }
    var others := [[("Origin", "null")], [("origin", "https://a.com")], [("Referer", "https://a.com/")], [("Referer", Own + ".evil.org/")],
                   [("Sec-Fetch-Site", "cross-site")], [("Sec-Fetch-Site", "same-site")], [("Origin", Own), ("Sec-Fetch-Site", "cross-site")]];
    for i := 0 to |others| { expect !IsOwn(from(others[i]), Own), i; }
    expect TrustedOrigin("https://a.com/") == Some("https://a.com") && TrustedOrigin("http://a.com:81/") == Some("http://a.com:81");
    var none := ["", "https://a.com/x", "https://a.com/?x", "https:", "/"];
    for i := 0 to |none| { expect TrustedOrigin(none[i]).None?, none[i]; }
  }

  method {:test} DecidesWhereToGo() {
    var trusted := [Own, "https://example.com"];
    var here := ["app://localhost/", "app://localhost/a?b", "https://example.com/x", "about:blank", "about:srcdoc", "blob:app://localhost/1-2"];
    for i := 0 to |here| {
      expect Decide(trusted, here[i], false) == Stay, here[i];
      expect Decide(trusted, here[i], true) == Stay, here[i];
    }
    var out := ["https://example.org/", "http://example.com/", "https://example.com.evil.org/", "mailto:a@example.com"];
    for i := 0 to |out| {
      expect Decide(trusted, out[i], true) == Browser, out[i];
      expect Decide(trusted, out[i], false) == Refuse, out[i];
    }
    var never := ["file:///etc/passwd", "javascript:alert(1)", "data:text/html,x", "blob:https://evil.org/1", "smb://a/b", "about:config", "vscode://x",
                  "https://a b", "https://a\nb", "https://a\0", "HTTPS://A.COM", "", "blob:"];
    for i := 0 to |never| { expect Decide(trusted, never[i], true) == Refuse, never[i]; }
  }

  // Answers with what it was asked, or sends elsewhere.
  class Echo extends Handling.Handler {
    const status: nat
    const location: string
    constructor (status: nat := 200, location: string := "") { this.status, this.location := status, location; }
    method Handle(request: Request) returns (response: Response)
      decreases *
    {
      if request.path == "/go" && request.query == "q=1" { return EmptyResponse(status).WithHeader("Location", location); }
      if request.path == "/again" { return EmptyResponse(302).WithHeader("Location", "/again"); }
      if request.path == "/lost" { return EmptyResponse(302); }
      var header := (name: string) => request.Header(name).GetOr("-");
      return TextResponse(200, MethodName(request.verb) + " " + request.path + "?" + request.query + " " + request.BodyText().GetOr("") + " "
        + Text.Join([header("Host"), header("Origin"), header("Sec-Fetch-Site"), header("Content-Type")], ","));
    }
  }

  method Ask(echo: Echo, request: Request) returns (status: nat, text: string)
    decreases *
  {
    var guarded := new Guarded(Own, echo);
    var response := guarded.Handle(request);
    return response.status, response.BodyText().GetOr("?");
  }

  function Post(path: string, headers: Headers := []): Request { Request(POST, path, "q=1", [("Content-Type", "a/b")] + headers, [104, 105]) }

  method {:test} KeepsStrangersOut()
    decreases *
  {
    var echo := new Echo();
    var status, text := Ask(echo, Post("/x", [("Origin", "https://evil.org")]));
    expect status == 403;
    status, text := Ask(echo, Post("/x", [("origin", "null")]));
    expect status == 403;
    // The program sees what a server on this machine would see.
    status, text := Ask(echo, Post("/x", [("Origin", Own), ("Host", "app.localhost"), ("Sec-Fetch-Site", "none")]));
    expect status == 200 && text == "POST /x?q=1 hi localhost,-,same-origin,a/b", text;
  }

  // The page says where its requests come from, whatever the program or a site behind it wants: that is how strangers are told apart.
  method {:test} RequestsSayWhereTheyAreFrom() {
    var response := WithReferrer(Response(200, [("referrer-policy", "no-referrer"), ("A", "b")], []));
    expect response.headers == [("A", "b"), ("Referrer-Policy", "same-origin")], response.headers;
  }

  method Follows(status: nat, location: string, headers: Headers, expected: string)
    decreases *
  {
    var echo := new Echo(status, location);
    var _, text := Ask(echo, Post("/go", headers));
    expect text == expected, Text.Join([location, text], " -> ");
  }

  method {:test} FollowsRedirects()
    decreases *
  {
    var get := (target: string) => "GET " + target + "  localhost,-,same-origin,-";
    Follows(303, "/a?b=c", [], get("/a?b=c"));
    Follows(302, "a", [], get("/a?"));
    Follows(301, "?x", [], get("/go?x"));
    Follows(303, "app://localhost/a#b", [], get("/a?"));
    Follows(303, "http://localhost/a", [], get("/a?"));
    Follows(303, "app://localhost", [], get("/?"));
    Follows(307, "/a", [], "POST /a? hi localhost,-,same-origin,a/b");
    Follows(303, "https://example.com/", [], "");       // not ours to follow
    Follows(303, "//example.com/", [], "");
    Follows(303, "mailto:a@b", [], "");
    var echo := new Echo();
    var status, text := Ask(echo, Post("/again"));
    expect status == 302;                                // it does not go on for ever
    status, text := Ask(echo, Post("/lost"));
    expect status == 302;
  }

  method {:test} PagesGoThereThemselves()
    decreases *
  {
    var page := [("Accept", "text/html,*/*")];
    var jump := (url: string) => "<!doctype html><meta http-equiv=\"refresh\" content=\"0;url='" + url + "'\">";
    Follows(303, "/a?b=c&d", page, jump("app://localhost/a?b=c&amp;d"));
    Follows(303, "https://example.com/'\"><script>", page, jump("https://example.com/%27%22%3E%3Cscript%3E"));
    Follows(307, "/a", page, "POST /a? hi localhost,-,same-origin,a/b");
  }

  method {:test} WritesScripts() {
    expect TellScript("saved", Json.Object([("a", Json.Number(1, 0))]))
        == "if(window.__plusHere)window.dispatchEvent(new CustomEvent(\"saved\",{detail:JSON.parse(\"{\\\"a\\\":1}\")}))";
    expect TellScript("a\"b", Json.String("\"</script>"))
        == "if(window.__plusHere)window.dispatchEvent(new CustomEvent(\"a\\\"b\",{detail:JSON.parse(\"\\\"\\\\\\\"</script>\\\"\")}))";
    expect Text.Contains(StartScript(Own), "{value:location.origin===\"app://localhost\"}") && Text.Contains(StartScript(""), "'__plusHere',{value:true}");
    expect ReadAnswer("{\"value\":[1]}") == Success(Json.Array([Json.Number(1, 0)]));
    expect ReadAnswer("{\"error\":\"no\"}") == Failure("no");
    var wrong := ["", "1", "{}", "{\"error\":1}", "{\"value\":1,\"error\":\"x\"}", "{\"value\":"];
    for i := 0 to |wrong| { expect ReadAnswer(wrong[i]).Failure?, wrong[i]; }
  }

  method {:test} TakesTheSameShareOfAnyScreen() {
    var made := (2560, 1600);
    expect Fitted(1467, 1029, made, made) == (1467, 1029) && Fitted(1467, 1029, made, (1280, 800)) == (734, 515);
    expect Fitted(1467, 1029, made, (1920, 1080)) == (990, 695) && Fitted(1467, 1029, made, (1080, 1920)) == (619, 434);
    expect Fitted(1467, 1029, made, (5120, 3200)) == (2934, 2058) && Fitted(1467, 1029, made, (0, 0)) == (1467, 1029) && Fitted(7, 7, (0, 5), (9, 9)) == (7, 7);
  }

  method {:test} KnowsWhoDraws() {
    expect ReadGraphics(Json.Array([Json.String("a"), Json.String("b")])) == Some(Graphics("a", "b"));
    expect ReadGraphics(Json.Array([Json.String("a")])).None? && ReadGraphics(Json.Null).None?;
    expect Graphics("", "").IsSoftware() && Graphics("llvmpipe (LLVM 20.1.2, 256 bits)", "").IsSoftware();
    expect Graphics("ANGLE (Google, Vulkan 1.3.0 (SwiftShader Device (Subzero)))", "").IsSoftware();
    expect Graphics("ANGLE (Microsoft, Microsoft Basic Render Driver Direct3D11)", "").IsSoftware();
    expect !Graphics("Apple GPU", "apple").IsSoftware() && !Graphics("ANGLE (NVIDIA, NVIDIA GeForce RTX 4070 Direct3D11)", "nvidia").IsSoftware();
  }
}
