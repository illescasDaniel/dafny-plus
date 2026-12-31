// Pages of another site in the window, because the program trusts that site with a place in it (`origins`), and what they do not get:
// the handler of the program, its events and its questions. The other site is a server of this program.
module Strangers {
  import opened Std.Wrappers
  import opened Plus.Http.Message
  import Plus.Clock
  import Plus.Desktop
  import Plus.Http.Assets
  import Plus.Http.Handling
  import Plus.Http.Server
  import Plus.Json
  import Plus.Shared
  import Plus.Text
  import Plus.Utf8

  type Log = Shared.Variable<seq<string>>

  method Add(log: Log, line: string) { var _ := log.Update((lines: seq<string>) => (lines + [line], ())); }

  // The other site: web/stranger.html, which says what it sees.
  class Other extends Handling.Handler {
    const log: Log
    constructor (log: Log) { this.log := log; }
    method Handle(request: Request) returns (response: Response)
      decreases *
    {
      match request.path {
        case "/said" => Add(log, "said " + request.query); return EmptyResponse(204);
        case "/open" => return TextResponse(200, "for all").WithHeader("Access-Control-Allow-Origin", "*");
        case "/closed" => return TextResponse(200, "for this site");
        case _ => return NotFoundResponse();
      }
    }
  }

  // The program that shows it. All that is not for its own page is written down.
  class Own extends Handling.Handler {
    const window: Desktop.Window
    const log: Log
    const other: string
    constructor (window: Desktop.Window, log: Log, other: string) { this.window, this.log, this.other := window, log, other; }

    method Handle(request: Request) returns (response: Response)
      decreases *
    {
      match request.path {
        case "/" => return BytesResponse(200, "text/html", Utf8.Encode(
          "<title>Own</title><iframe id='f'></iframe><script>if(!sessionStorage.once){sessionStorage.once=1;"
          + "dafny.touch().then(()=>{f.src='" + other + "/stranger.html?frame';fetch('/start',{method:'POST',body:new Blob(['x'])})})}</script>"));
        case "/start" => Look(); return EmptyResponse(204);
        case "/favicon.ico" => return NotFoundResponse();   // Chromium looks for the icon of a window here
        case _ =>
          Add(log, "reached " + MethodName(request.verb) + " " + request.path + "?" + request.query);
          return BytesResponse(200, "text/javascript", Utf8.Encode("window.leaked='secret'"));
      }
    }

    method WaitFor(line: string)
      decreases *
    {
      for i := 0 to 100 {
        var lines := log.Read();
        if line in lines { break; }
        Clock.Sleep(100);
      }
      Clock.Sleep(1500);   // for what it tries
    }

    // What our own page can read from the other site: what that site gives to all, as in a browser. No server of the internet is asked,
    // because then this would wait for the network of the machine.
    method Fetch(path: string)
      decreases *
    {
      var answer := window.Evaluate("fetch('" + other + path + "').then(r => r.text(), () => 'refused')");
      Add(log, "our page asks for " + path + ": " + if answer.Success? then Json.Write(answer.value) else Desktop.Describe(answer.error));
    }

    method Look()
      decreases *
    {
      if window.options.origins == [] {
        Fetch("/open");
        Fetch("/closed");
        Clock.Sleep(1500);
        window.Close();
        return;
      }
      WaitFor("said frame-is-here");
      var _ := window.Evaluate("void setTimeout(() => location.href = '" + other + "/stranger.html?main')");
      WaitFor("said main-is-here");
      window.Tell("secret", Json.String("secret"));
      var answer := window.Evaluate("document.title");
      Add(log, "asked " + if answer.Success? then Json.Write(answer.value) else Desktop.Describe(answer.error));
      // The stranger goes back to where the window came from.
      for i := 0 to 100 {
        answer := window.Evaluate("document.title");
        if answer == Success(Json.String("Own")) { break; }   // "" while it loads
        Clock.Sleep(100);
      }
      Add(log, "back at " + if answer.Success? then Json.Write(answer.value) else Desktop.Describe(answer.error));
      window.Close();
    }
  }

  // What the function below reaches.
  class Touched extends Handling.Handler {
    const log: Log
    constructor (log: Log) { this.log := log; }
    method Handle(request: Request) returns (response: Response) { Add(log, "called"); return EmptyResponse(204); }
  }

  function Calls(): seq<Desktop.Function> {
    [Desktop.Call("touch", Desktop.Nothing(), Desktop.Nothing(), (_: ()) => Desktop.AskTheSite(Request(GET, "/", "", [], [])).Map((_: Response) => ()))]
  }

  class Show extends Server.Program<Result<(), Desktop.Error>> {
    const other: string
    const log: Log
    constructor (other: string, log: Log) { this.other, this.log := other, log; }
    method Run() returns (result: Result<(), Desktop.Error>)
      decreases *
    {
      // First without `origins`: the other site is not even shown.
      var window := Desktop.New(Desktop.Options("Nobody", width := 400, height := 300));
      var own := new Own(window, log, other);
      result := window.Run(Desktop.Served(own), calls := Calls());
      if result.Failure? { return; }
      Add(log, "trusted from here");
      var touched := new Touched(log);
      window := Desktop.New(Desktop.Options("Strangers", width := 400, height := 300, origins := [other]), Some(touched));
      own := new Own(window, log, other);
      result := window.Run(Desktop.Served(own), calls := Calls());
    }
  }

  // What was seen. It has to be exactly what Expected says.
  method Try(files: Assets.Files) returns (seen: seq<string>)
    decreases *
  {
    var log := Shared.NewVariable<seq<string>>([]);
    var site := new Other(log);
    var folder := new Assets.Folder(files, Some(site));
    for port := 18610 to 18660 {
      var show := new Show("http://127.0.0.1:" + Json.Write(Json.Number(port, 0)), log);
      var ended: Result<Result<(), Desktop.Error>, Server.Error> := Server.ServeWhile(Server.Local(port), folder, show);
      if ended == Failure(Server.AddressInUse) { continue; }   // another one of these programs
      if ended.Failure? { return ["the server does not start"]; }
      if ended.value.Failure? { return [Desktop.Describe(ended.value.error)]; }
      seen := log.Read();
      seen := WithoutReturn(seen);
      return;
    }
    return ["no port is free"];
  }

  // With our page, its frame comes back too, and says again that it is there when there is time for it before the window closes.
  function WithoutReturn(lines: seq<string>): seq<string> {
    var n := |lines|;
    if n >= 3 && lines[n - 3..n - 1] == ["said main-goes-back", "said frame-is-here"] then lines[..n - 2] + lines[n - 1..] else lines
  }

  const Expected := ["our page asks for /open: \"for all\"", "our page asks for /closed: \"refused\"",
    "trusted from here", "called", "said frame-is-here", "said main-is-here", "asked the script failed: the window shows a page of another site", "said main-goes-back", "back at \"Own\""]
}
