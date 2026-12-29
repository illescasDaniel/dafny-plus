module Live {
  import opened Std.Wrappers
  import opened Plus.Http.Message
  import Plus.Clock
  import Plus.Desktop
  import Plus.DesktopRules
  import Plus.Env
  import Plus.Http.Assets
  import Plus.Http.Handling
  import Plus.Json
  import Plus.Text
  import Plus.Utf8

  function S(text: string): Json.Json { Json.String(text) }
  function N(n: int): Json.Json { Json.Number(n, 0) }

  // What each check of web/page.js has to end with.
  const Expected: seq<(string, Json.Json)> := [
    ("get", S("GET /echo a=1&b=%20 localhost same-origin -")), ("text", S("h\U{e9} \U{1f600}")),
    ("json", S("PUTapplication/json{\"a\":1}")), ("remove", S("DELETE")), ("blob", S("a/b blob!")), ("form", Json.Bool(true)), ("search", S("q=1+2")),
    ("bytes", S("hi")), ("request", S("r")), ("xhr", S("abc")), ("xhrBlob", S("a/b bl")), ("xhrForm", Json.Bool(true)), ("large", N(3000000)),
    ("largeAnswer", N(20000000)), ("missing", S("404 text/plain; charset=utf-8")), ("header", S("yes")), ("created", N(201)),
    ("redirect", S("GETmoved")), ("halt", N(500)), ("many", Json.Bool(true)), ("abort", S("AbortError")), ("worker", S("worker")), ("module", N(42)),
    ("secure", Json.Bool(true)), ("stored", S("b")), ("stranger", S("refused")), ("leaves", S("stays")), ("own", Json.Bool(true)),
    ("webgl", S("255 102 51 255"))]

  class Site extends Handling.Handler {
    const window: Desktop.Window
    const isQuick: bool
    var failed: nat
    constructor (window: Desktop.Window, isQuick: bool) { this.window, this.isQuick, failed := window, isQuick, 0; }

    method Handle(request: Request) returns (response: Response)
      decreases *
    {
      match request.path {
        case "/echo" =>
          var header := (name: string) => S(request.Header(name).GetOr("-"));
          return JsonResponse(200, Json.Object([("verb", S(MethodName(request.verb))), ("path", S(request.path)), ("query", S(request.query)),
            ("host", header("Host")), ("site", header("Sec-Fetch-Site")), ("origin", header("Origin")), ("type", header("Content-Type")),
            ("body", S(request.BodyText().GetOr("not a text")))]));
        case "/created" => return TextResponse(201, "").WithHeader("X-Made", "yes");
        case "/moved" => return EmptyResponse(303).WithHeader("Location", "echo?moved");
        case "/form" =>
          print "  the form sent ", request.BodyText().GetOr("?"), "\n";
          return EmptyResponse(303).WithHeader("Location", "/after?sent");
        case "/after" => return BytesResponse(200, "text/html", Utf8.Encode("<title>After</title>"));
        case "/save" => return TextResponse(200, "saved");
        case "/large" => return BytesResponse(200, "application/octet-stream", seq(20_000_000, _ => 7));
        case "/halt" =>
          expect false, "this is part of the test";
          return EmptyResponse(200);
        case "/start" => TryAll(); return EmptyResponse(204);
        case _ => return NotFoundResponse();
      }
    }

    method Check(name: string, ok: bool, found: string)
      modifies this
      ensures failed >= old(failed)
    {
      print if ok then "ok " else "FAILED ", name, if ok then "" else ": " + found, "\n";
      if !ok { failed := failed + 1; }
    }

    // Runs in the handler of a request that the page made, so it is on another thread than the window.
    method TryAll()
      decreases *
    {
      for i := 0 to |Expected| {
        var (name, wanted) := Expected[i];
        var found := window.Evaluate("check(" + Json.WriteString(name) + ")");
        Check(name, found == Success(wanted), Show(found));
      }
      window.Tell("greet", S("a'\"</script>\U{2028}\\"));
      window.Tell("greet", Json.Array([N(1), Json.Null]));
      var heard := window.Evaluate("document.getElementById('heard').textContent");
      Check("events", heard == Success(S("\"a'\\\"</script>\U{2028}\\\\\"[1,null]")), Show(heard));
      var broken := window.Evaluate("1 +");
      Check("no expression", broken.Failure? && broken.error.ScriptFailed?, Show(broken));
      broken := window.Evaluate("(() => { throw new Error('mine') })()");
      Check("a script that throws", broken.Failure? && broken.error.ScriptFailed? && Text.Contains(broken.error.message, "mine"), Show(broken));
      broken := window.Evaluate("new Promise(() => {})", 200);
      Check("a script without end", broken == Failure(Desktop.Timeout), Show(broken));
      var size := window.Evaluate("[innerWidth, innerHeight]");
      Check("size", size == Success(Json.Array([N(700), N(500)])), Show(size));
      window.Resize(640, 480);
      window.SetTitle("Another \U{2713}");
      Clock.Sleep(500);
      size := window.Evaluate("[innerWidth, innerHeight]");
      Check("resize", size == Success(Json.Array([N(640), N(480)])), Show(size));
      var graphics := window.Graphics();
      Check("graphics", graphics.Success? && graphics.value.webgl != "", "");
      print "  ", if graphics.Success? then "WebGL: " + graphics.value.webgl + "; WebGPU: " + graphics.value.webgpu
        + (if graphics.value.IsSoftware() then " (by the processor)" else " (by the GPU)") else Desktop.Describe(graphics.error), "\n";
      var agent := window.Evaluate("navigator.userAgent + ' ' + origin");
      print "  ", Show(agent), "\n";

      // A second window, from here. It closes itself.
      var second := Desktop.New(Desktop.Options("Second", width := 300, height := 200));
      var site := new Second(second);
      var ended := second.Run(Desktop.Served(site));
      Check("second window", ended.Success?, if ended.Failure? then Desktop.Describe(ended.error) else "");
      ended := second.Run(Desktop.Served(site));
      Check("a window opens once", ended == Failure(Desktop.NotOpen), "");
      var late := second.Evaluate("1");
      Check("a closed window", late == Failure(Desktop.NotOpen), Show(late));

      // A form changes the page, and is followed by another one, as after a POST to a server.
      var _ := window.Evaluate("void document.getElementById('send').click()");
      var after := Failure(Desktop.Timeout);
      for i := 0 to 50 {
        after := window.Evaluate("document.title + ' ' + location.pathname + location.search", 500);
        if after == Success(S("After /after?sent")) { break; }
        Clock.Sleep(100);
      }
      Check("form", after == Success(S("After /after?sent")), Show(after));
      if !isQuick { Clock.Sleep(60_000); }
      window.Close();
    }
  }

  class Second extends Handling.Handler {
    const window: Desktop.Window
    constructor (window: Desktop.Window) { this.window := window; }
    method Handle(request: Request) returns (response: Response)
      decreases *
    {
      if request.path == "/end" { window.Close(); return EmptyResponse(204); }
      return BytesResponse(200, "text/html", Utf8.Encode("<h1>Second</h1><script>fetch('/end')</script>"));
    }
  }

  function Show(found: Result<Json.Json, Desktop.Error>): string {
    if found.Success? then Json.Write(found.value) else Desktop.Describe(found.error)
  }

  method Main(args: seq<string>)
    decreases *
  {
    var files := Assets.Load("web");
    if files.Failure? { print files.error, "\n"; Env.Exit(1); }
    var gpu := if "never" in args then Desktop.Never else if "always" in args then Desktop.Always else Desktop.Auto;
    var window := Desktop.New(Desktop.Options("Live", width := 700, height := 500, gpu := gpu, data := if "keep" in args then "plus-desktop-live" else ""));
    var site := new Site(window, !("stay" in args));
    var folder := new Assets.Folder(files.value, Some(site));
    window.Tell("start");      // waits for the page
    var ended := window.Run(Desktop.Served(folder));
    if ended.Failure? { print Desktop.Describe(ended.error), "\n"; Env.Exit(2); }
    print if site.failed == 0 then "all fine\n" else "something failed\n";
    if site.failed > 0 { Env.Exit(1); }
  }
}
