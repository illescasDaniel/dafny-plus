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
  import Plus.Parse
  import Plus.Shared
  import Plus.Text
  import Plus.Utf8
  import Ends
  import Strangers
  import RunWhole

  function S(text: string): Json.Json { Json.String(text) }
  function N(n: int): Json.Json { Json.Number(n, 0) }

  // What each check of web/page.js has to end with.
  const Expected: seq<(string, Json.Json)> := [
    ("get", S("GET /echo a=1&b=%20 localhost same-origin -")), ("text", S("h\U{e9} \U{1f600}")),
    ("json", S("PUTapplication/json{\"a\":1}")), ("remove", S("DELETE")), ("blob", S("a/b blob!")), ("form", Json.Bool(true)), ("longText", Json.Bool(true)), ("search", S("q=1+2")),
    ("bytes", S("hi")), ("request", S("r")), ("xhr", S("abc")), ("xhrBlob", S("a/b bl")), ("xhrForm", Json.Bool(true)), ("large", N(3000000)),
    ("largeAnswer", N(20000000)), ("missing", S("404 text/plain; charset=utf-8")), ("header", S("yes")), ("created", N(201)),
    ("redirect", S("GETmoved")), ("halt", N(500)), ("many", Json.Bool(true)), ("abort", S("AbortError")), ("worker", S("worker")), ("module", N(42)),
    ("secure", Json.Bool(true)), ("stored", S("b")), ("leaves", S("stays")), ("own", Json.Bool(true)),
    ("culture", S("Fenster")), ("srcdoc", S("inside")), ("madeFile", S("alive")),
    ("webgl", S("255 102 51 255"))]

  class Site extends Handling.Handler {
    const window: Desktop.Window
    const files: Assets.Files
    const isQuick: bool
    const hasGl: bool
    constructor (window: Desktop.Window, files: Assets.Files, isQuick: bool, hasGl: bool) {
      this.window, this.files, this.isQuick, this.hasGl := window, files, isQuick, hasGl;
    }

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
        case "/stays" =>
          var other := Desktop.New(Desktop.Options("Stays", width := 300, height := 200));
          var plain := new Plain();
          var ended := other.Run(Desktop.Served(plain));
          print "ok a window that is open when the first one closes: ", if ended.Failure? then Desktop.Describe(ended.error) else "closed", "\n";
          return EmptyResponse(204);
        case "/start" => TryAll(); return EmptyResponse(204);
        case _ => return NotFoundResponse();
      }
    }

    method Check(name: string, ok: bool, found: string) returns (failed: nat) {
      print if ok then "ok " else "FAILED ", name, if ok then "" else ": " + found, "\n";
      return if ok then 0 else 1;
    }

    // Runs in the handler of a request that the page made, so it is on another thread than the window.
    method TryAll()
      decreases *
    {
      var failed, one := 0, 0;
      for i := 0 to |Expected| {
        var (name, wanted) := Expected[i];
        var found := window.Evaluate("check(" + Json.WriteString(name) + ")");
        // A virtual machine without any GPU, where nothing in the web view draws WebGL: only for CI, which says so.
        if name == "webgl" && !hasGl { print "SKIPPED webgl: ", Show(found), "\n"; continue; }
        one := Check(name, found == Success(wanted), Show(found));
        failed := failed + one;
      }
      window.Tell("greet", S("a'\"</script>\U{2028}\\"));
      window.Tell("greet", Json.Array([N(1), Json.Null]));
      var heard := window.Evaluate("document.getElementById('heard').textContent");
      one := Check("events", heard == Success(S("\"a'\\\"</script>\U{2028}\\\\\"[1,null]")), Show(heard));
      failed := failed + one;
      var broken := window.Evaluate("1 +");
      one := Check("no expression", broken.Failure? && broken.error.ScriptFailed?, Show(broken));
      failed := failed + one;
      broken := window.Evaluate("(() => { throw new Error('mine') })()");
      one := Check("a script that throws", broken.Failure? && broken.error.ScriptFailed? && Text.Contains(broken.error.message, "mine"), Show(broken));
      failed := failed + one;
      broken := window.Evaluate("new Promise(() => {})", 200);
      one := Check("a script without end", broken == Failure(Desktop.Timeout), Show(broken));
      failed := failed + one;
      var size := window.Evaluate("[innerWidth, innerHeight]");
      one := Check("size", size == Success(Json.Array([N(700), N(500)])), Show(size));
      failed := failed + one;
      window.Resize(640, 480);
      window.SetTitle("Another \U{2713}");
      Clock.Sleep(500);
      size := window.Evaluate("[innerWidth, innerHeight]");
      one := Check("resize", size == Success(Json.Array([N(640), N(480)])), Show(size));
      failed := failed + one;
      var graphics := window.Graphics();
      one := Check("graphics", graphics.Success? && (graphics.value.webgl != "" <==> hasGl), "");
      failed := failed + one;
      print "  ", if graphics.Success? then "WebGL: " + graphics.value.webgl + "; WebGPU: " + graphics.value.webgpu
        + (if graphics.value.IsSoftware() then " (by the processor)" else " (by the GPU)") else Desktop.Describe(graphics.error), "\n";
      var agent := window.Evaluate("navigator.userAgent + ' ' + origin");
      print "  ", Show(agent), "\n";

      // A second window, from here. It closes itself.
      var second := Desktop.New(Desktop.Options("Second", width := 300, height := 200));
      var site := new Second(second);
      var ended := second.Run(Desktop.Served(site));
      one := Check("second window", ended.Success?, if ended.Failure? then Desktop.Describe(ended.error) else "");
      failed := failed + one;
      ended := second.Run(Desktop.Served(site));
      one := Check("a window opens once", ended == Failure(Desktop.NotOpen), "");
      failed := failed + one;
      var late := second.Evaluate("1");
      one := Check("a closed window", late == Failure(Desktop.NotOpen), Show(late));
      failed := failed + one;

      // `closed` is that of each Run, and the limit only for the first window: the handler of this one goes on for longer.
      var closed := Shared.NewVariable(false);
      var steps := Shared.NewVariable(0);
      var fourth := Desktop.New(Desktop.Options("Fourth", width := 300, height := 200));
      var watches := new Watches(fourth, closed, steps);
      ended := fourth.Run(Desktop.Served(watches), closed := Some(closed), endsWithin := Some(100));
      var done := steps.Read();
      one := Check("a second window that is closed while its handler runs", ended.Success? && done == 2, if done == 1 then "its handler is cut" else "its handler saw nothing");
      failed := failed + one;
      // It is open, and this is one of its handlers, which must not wait for itself.
      closed := Shared.NewVariable(false);
      ended := window.Run(Desktop.Served(site), closed := Some(closed), endsWithin := Some(100));
      var isClosed := closed.Read();
      one := Check("a window that is open already", ended == Failure(Desktop.NotOpen) && isClosed, "");
      failed := failed + one;

      // Windows that are closed while the user is asked something.
      var asks := [("a download", "document.querySelector('a').click()"), ("a file dialog", "fetch('/choose')"), ("an alert", "setTimeout(() => alert('?'))")];
      for i := 0 to |asks| {
        var third := Desktop.New(Desktop.Options("Third", width := 300, height := 200));
        var saves := new Saves(third, asks[i].1);
        ended := third.Run(Desktop.Served(saves));
        one := Check("closed during " + asks[i].0, ended.Success?, if ended.Failure? then Desktop.Describe(ended.error) else "");
        failed := failed + one;
      }

      var seen := Strangers.Try(files);
      one := Check("pages of another site", seen == Strangers.Expected, Text.Join(seen, "\n    "));
      failed := failed + one;
      var wrong := Desktop.New(Desktop.Options("Wrong", origins := ["https:"]));
      ended := wrong.Run(Desktop.Served(site));
      one := Check("origins that are none", ended.Failure? && ended.error.Other?, "");
      failed := failed + one;

      // A form changes the page, and is followed by another one, as after a POST to a server.
      var _ := window.Evaluate("void document.getElementById('send').click()");
      var after := Failure(Desktop.Timeout);
      for i := 0 to 50 {
        after := window.Evaluate("document.title + ' ' + location.pathname + location.search", 500);
        if after == Success(S("After /after?sent")) { break; }
        Clock.Sleep(100);
      }
      one := Check("form", after == Success(S("After /after?sent")), Show(after));
      failed := failed + one;
      if !isQuick { Clock.Sleep(60_000); }
      if failed != 0 { print "something failed\n"; Env.Exit(1); }
      // The first window too, with another one that is still open, and nothing opens after it.
      if isQuick { var _ := window.Evaluate("void fetch('/stays')"); Clock.Sleep(1500); }
      if isQuick { var _ := window.Evaluate("void setTimeout(() => alert('the end'))"); Clock.Sleep(700); }
      window.Close();
      var last := Desktop.New(Desktop.Options("Late"));
      ended := last.Run(Desktop.Served(site));
      print "ok a window that comes late: ", if ended.Failure? then Desktop.Describe(ended.error) else "closed at once", "\n";   // or this does not end
    }
  }

  class Plain extends Handling.Handler {
    constructor () {}
    method Handle(request: Request) returns (response: Response) { return BytesResponse(200, "text/html", Utf8.Encode("<h1>Stays</h1>")); }
  }

  class Second extends Handling.Handler {
    const window: Desktop.Window
    const sizes: string
    constructor (window: Desktop.Window, sizes: string := "") { this.window, this.sizes := window, sizes; }
    method Handle(request: Request) returns (response: Response)
      decreases *
    {
      if request.path == "/end" {
        if request.query != "" { IsHalf(request.query); }
        window.Close();
        return EmptyResponse(204);
      }
      return BytesResponse(200, "text/html",
        // Chrome knows the size of its frame, and so that of the page, only after the page is there.
        Utf8.Encode("<h1>Second</h1><script>setTimeout(() => fetch('/end" + sizes + "')" + (if sizes == "" then "" else ", 1000") + ")</script>"));
    }
  }

  // Its handler ends the window, sees that in `closed`, and then goes on for a while.
  class Watches extends Handling.Handler {
    const window: Desktop.Window
    const closed: Shared.Variable<bool>
    const steps: Shared.Variable<int>
    constructor (window: Desktop.Window, closed: Shared.Variable<bool>, steps: Shared.Variable<int>) {
      this.window, this.closed, this.steps := window, closed, steps;
    }
    method Handle(request: Request) returns (response: Response)
      decreases *
    {
      if request.path != "/end" { return BytesResponse(200, "text/html", Utf8.Encode("<h1>Fourth</h1><script>fetch('/end')</script>")); }
      window.Close();
      var isClosed := Ends.WaitFor(closed);
      if isClosed {
        Shared.Write(steps, 1);
        Clock.Sleep(1000);
        Shared.Write(steps, 2);
      }
      return EmptyResponse(204);
    }
  }

  predicate IsNear(a: int, b: int) { -2 <= a - b <= 2 }

  // The window has the size that is right for this screen, when half of one is right.
  method IsHalf(query: string) {
    var found := Text.Split(query, ',');
    var n: seq<nat> := seq(|found|, i requires 0 <= i < |found| => Parse.Nat(found[i]).GetOr(0));
    var right := if |n| == 4 then DesktopRules.Fitted(300, 200, (600, 400), (n[2], n[3])) else (0, 0);
    if right.0 > 300 && |n| == 4 && IsNear(n[0], right.0) && IsNear(n[1], right.1) { print "ok a window for this screen: ", query, "\n"; }
    else { print "FAILED a window for this screen: ", query, " and not ", right, "\n"; Env.Exit(1); }
  }

  class Saves extends Handling.Handler {
    const window: Desktop.Window
    const script: string
    constructor (window: Desktop.Window, script: string) { this.window, this.script := window, script; }
    method Handle(request: Request) returns (response: Response)
      decreases *
    {
      match request.path {
        case "/choose" =>
          var chosen := window.ChooseNewFile("a.txt");
          if chosen != Failure(Desktop.NotOpen) { print "FAILED a file dialog of a closed window\n"; Env.Exit(1); }
          return EmptyResponse(204);
        case "/end" => Clock.Sleep(2000); window.Close(); return EmptyResponse(204);
        case "/file" => return TextResponse(200, "saved");
        case _ => return BytesResponse(200, "text/html",
          // The page goes on while a dialog is open; an alert stops it, so the end is asked for before.
          Utf8.Encode("<a href='/file' download='a.txt'>a</a><script>fetch('/end');" + script + "</script>"));
      }
    }
  }

  function Show(found: Result<Json.Json, Desktop.Error>): string {
    if found.Success? then Json.Write(found.value) else Desktop.Describe(found.error)
  }

  method Main(args: seq<string>)
    decreases *
  {
    if "browser" in args {     // opens an address, without a window
      var ok := Desktop.OpenInBrowser("https://example.com/a?b=c");
      print if ok then "opened\n" else "not opened\n";
      return;
    }
    if |args| > 2 && args[1] == "ends" { Ends.Run(args[2], "left" in args); return; }   // see ends.sh
    var files := Assets.Load("web");
    if files.Failure? { print files.error, "\n"; Env.Exit(1); }
    if "strangers" in args {   // only these
      var seen := Strangers.Try(files.value);
      print Text.Join(seen, "\n"), if seen == Strangers.Expected then "\nall fine\n" else "\nFAILED\n";
      return;
    }
    if "whole" in args {
      expect "icon.png" in files.value;
      RunWhole.Run(files.value["icon.png"]);
      return;
    }
    var gpu := if "never" in args then Desktop.Never else if "always" in args then Desktop.Always else Desktop.Auto;
    var window := Desktop.New(Desktop.Options("Live", width := 700, height := 500, gpu := gpu, data := if "keep" in args then "plus-desktop-live" else "",
                                             webgpu := "webgpu" in args));
    var site := new Site(window, files.value, !("stay" in args), !("no-webgl" in args));
    var folder := new Assets.Folder(files.value, Some(site));
    window.Tell("start");      // waits for the page
    var ended := window.Run(Desktop.Served(folder));
    if ended.Failure? { print Desktop.Describe(ended.error), "\n"; Env.Exit(2); }
    // One after the other.
    var next := Desktop.New(Desktop.Options("Next", width := 300, height := 200, screen := Some((600, 400))));
    var second := new Second(next, "?' + [innerWidth, innerHeight, screen.availWidth, screen.availHeight] + '");
    ended := next.Run(Desktop.Served(second));
    if ended.Failure? { print "FAILED the next window: ", Desktop.Describe(ended.error), "\n"; Env.Exit(1); }
    print "ok the next window\nall fine\n";
  }
}
