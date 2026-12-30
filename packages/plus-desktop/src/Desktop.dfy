// Plus.Desktop: windows that show a page, with the web view that the system has. Externs in Desktop*Externs.cs: WebKitGTK on Linux,
// WKWebView on macOS, WebView2 on Windows.
//
//   var window := Desktop.New(Desktop.Options("Notes"));
//   var ended := window.Run(Desktop.Served(site));      // returns when the window is closed
//
// The page is served by a handler, the same as for Plus.Http.Server, but without a server: no port is open, and fetch("/notes") in the page
// is a call of site.Handle.
module Plus.Desktop {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import Handling = Http.Handling
  import Json
  import Rules = DesktopRules

  datatype Error =
    // The web view of the system is not installed. The message says what to install.
    | NoWebView(message: string)
    // Nobody sees windows here, for example in a container or over ssh; or, on macOS, this is not the first thread of the program.
    | NoDisplay(message: string)
    // The window is closed, or not open yet.
    | NotOpen
    | Timeout
    // What JavaScript said about the script.
    | ScriptFailed(message: string)
    | Other(message: string)

  function Describe(error: Error): string {
    match error
    case NoWebView(message) => "no web view: " + message
    case NoDisplay(message) => "no window can be shown: " + message
    case NotOpen => "the window is not open"
    case Timeout => "the page took too long"
    case ScriptFailed(message) => "the script failed: " + message
    case Other(message) => message
  }

  // Who draws the page, WebGL and WebGPU included.
  datatype Gpu =
    // The GPU, but not where that is known to leave windows empty: see Desktop.md.
    | Auto
    // The GPU, also where the web view would rather not.
    | Always
    // The processor. macOS knows no such choice and uses the GPU all the same.
    | Never

  datatype Shape = Normal | Maximized | Fullscreen

  datatype Options = Options(
    title: string,
    width: nat := 1024,            // in the units of the page, as in CSS; without the frame of the window
    height: nat := 720,
    minWidth: nat := 320,
    minHeight: nat := 240,
    resizable: bool := true,
    shape: Shape := Normal,
    gpu: Gpu := Auto,
    data: string := "",            // a name of this program, such as "notes": what the page stores is kept under it. "": nothing is kept
    icon: seq<uint8> := [],        // a PNG file
    origins: seq<string> := [],    // other sites whose pages can be in the window, such as "https://example.com"
    devTools: bool := false)       // the inspector of the web view, in its context menu

  datatype Page =
    // The answers of a handler. The window starts at `path`.
    | Served(handler: Handling.Handler, path: string := "/")
    // A server that is running already, such as "http://127.0.0.1:8080/".
    | At(url: string)

  // For dialogs: Filter("Pictures", ["png", "jpg"]). Without any, all files are shown.
  datatype Filter = Filter(name: string, extensions: seq<string>)

  method New(options: Options) returns (window: Window) {
    var native := NewNative(options);
    window := new Window(options, native);
  }

  // One window, from New. Any thread can call its methods, those of the handler too. What changes the window does nothing when it is
  // closed, and is done when it opens if that is still to come.
  class Window {
    const options: Options
    const native: Native

    constructor (options: Options, native: Native) { this.options, this.native := options, native; }

    // Shows the window, and returns when it is closed. No handler of the page is running any more then, so one that never ends keeps this
    // from returning. The first call has to be on the first thread of the program, where Main is, and its end closes all other windows.
    // One from a handler opens another window next to it. A window can be opened once.
    method Run(page: Page) returns (r: Result<(), Error>)
      decreases *
    {
      var trusted: seq<string> := [];
      for i := 0 to |options.origins| {
        var address := native.Address(options.origins[i]);
        var origin := Rules.TrustedOrigin(address);
        if origin.None? { return Failure(Other("this is not an origin, such as \"https://example.com\": " + options.origins[i])); }
        trusted := trusted + [origin.value];
      }
      match page {
        case Served(handler, path) =>
          var own := native.Origin();
          var guarded := new Rules.Guarded(own, handler);
          var origins := [own] + trusted;
          r := native.Run(own + (if "/" <= path then path else "/" + path), Some(guarded), Rules.StartScript(own) + Rules.DownloadScript,
                          (url: string, byUser: bool) => Rules.Decide(origins, url, byUser));
        case At(url) =>
          var address := native.Address(url);
          if Rules.OriginOf(address) == "" { return Failure(Other("this is not the address of a server: " + url)); }
          var origins := [Rules.OriginOf(address)] + trusted;
          r := native.Run(address, None, Rules.StartScript(""), (url: string, byUser: bool) => Rules.Decide(origins, url, byUser));
      }
    }

    method Close() { native.Close(); }
    method SetTitle(title: string) { native.SetTitle(title); }
    method Resize(width: nat, height: nat) { native.Resize(width, height); }
    method Reshape(shape: Shape) { native.Reshape(shape); }
    method Minimize() { native.Minimize(); }

    // In front of the others, also when it was minimized. Some systems only let it blink.
    method Focus() { native.Focus(); }

    // ---- the page

    // With `Served`, both are only for the pages of the handler: while the window shows one of `origins`, events are dropped and questions fail.

    // An event for the page: addEventListener("saved", event => event.detail). Those before the page is there wait for it.
    method Tell(name: string, value: Json.Json := Json.Null) {
      native.Tell(Rules.TellScript(name, value));
    }

    // The value of an expression in JavaScript, "document.title" or "(() => { ...; return x })()", or what its promise ends with.
    // Never put a text of somebody else into it: that would run as a script. Use Tell for values.
    method Evaluate(expression: string, timeoutMilliseconds: nat := 10_000) returns (r: Result<Json.Json, Error>) {
      var id := native.NewId();
      var answer :- native.Ask(id, Rules.AskScript(id, expression), Rules.CheckScript(id), timeoutMilliseconds);
      return Rules.ReadAnswer(answer).MapFailure((message: string) => ScriptFailed(message));
    }

    // What the page draws with: to see that it is the GPU, or to choose something simpler where it is not.
    method Graphics() returns (r: Result<Rules.Graphics, Error>) {
      var answer :- Evaluate(Rules.GraphicsScript);
      var graphics := Rules.ReadGraphics(answer);
      if graphics.None? { return Failure(Other("the page gave no answer about its graphics")); }
      var renderer := native.Renderer();
      return Success(if renderer != "" && graphics.value.webgl != "" then graphics.value.(webgl := renderer) else graphics.value);
    }

    // ---- dialogs of the system. They return when the user has chosen; `folder` is where they begin.

    // Files that are there. None of them when the user changed their mind.
    method ChooseFiles(title: string := "", folder: string := "", filters: seq<Filter> := [], several: bool := true)
      returns (r: Result<seq<string>, Error>)
    {
      r := native.Choose(Existing(several), title, folder, "", filters);
    }

    method ChooseFolder(title: string := "", folder: string := "") returns (r: Result<Option<string>, Error>) {
      var chosen :- native.Choose(Folder, title, folder, "", []);
      return Success(if |chosen| == 0 then None else Some(chosen[0]));
    }

    // Where to write a file. The user was asked if there is one with this name already.
    method ChooseNewFile(name: string := "", title: string := "", folder: string := "", filters: seq<Filter> := [])
      returns (r: Result<Option<string>, Error>)
    {
      var chosen :- native.Choose(New_, title, folder, name, filters);
      return Success(if |chosen| == 0 then None else Some(chosen[0]));
    }
  }

  // Shows a web address or writes a mail, with the program that the user has for it. False: it is neither, or it could not be started.
  method OpenInBrowser(url: string) returns (ok: bool) {
    if !Rules.IsForBrowser(url) { return false; }
    ok := OpenRaw(url);
  }

  // The folder of this program for files that stay, such as a database: ~/.local/share/NAME on Linux, ~/Library/Application Support/NAME on
  // macOS, %LOCALAPPDATA%\NAME on Windows. It is made if it is not there. `name` is the one for `data` in the options: pages are kept in it too.
  method DataFolder(name: string) returns (r: Result<string, Error>) {
    var folder, problem := FolderRaw(name);
    return if problem == "" then Success(folder) else Failure(Other(problem));
  }

  // ---------------------------------------------------------------- externs

  method {:extern "Plus.DesktopExterns", "DataFolder"} FolderRaw(name: string) returns (folder: string, problem: string)
  datatype Choice = Existing(several: bool) | Folder | New_

  method {:extern "Plus.DesktopExterns", "New"} {:axiom} NewNative(options: Options) returns (native: Native)
  method {:extern "Plus.DesktopExterns", "OpenInBrowser"} OpenRaw(url: string) returns (ok: bool)

  // What a Window is made of. Nothing for programs.
  class {:extern "Native"} Native {
    // The origin of the pages of a handler, which is not the same on all systems.
    method {:extern "Origin"} Origin() returns (origin: string)
    // The address as browsers write it, or "".
    method {:extern "Address"} Address(url: string) returns (address: string)
    // Runs `start` before the scripts of the page, asks `decide` before the window goes anywhere, and the handler for all below Origin().
    method {:extern "Run"} Run(url: string, handler: Option<Handling.Handler>, start: string, decide: (string, bool) -> Rules.Decision)
      returns (r: Result<(), Error>)
      decreases *
    method {:extern "Close"} Close()
    method {:extern "SetTitle"} SetTitle(title: string)
    method {:extern "Resize"} Resize(width: nat, height: nat)
    method {:extern "Reshape"} Reshape(shape: Shape)
    method {:extern "Minimize"} Minimize()
    method {:extern "Focus"} Focus()
    method {:extern "Tell"} Tell(script: string)
    // Letters and digits that no page can guess.
    method {:extern "NewId"} NewId() returns (id: string)
    // Runs both scripts, and waits until the page says something that begins with `id` and a space: what comes after that.
    method {:extern "Ask"} Ask(id: string, script: string, check: string, milliseconds: nat) returns (r: Result<string, Error>)
    // What draws, where the page is not told: WebKitGTK says "Apple GPU" to all. Otherwise "".
    method {:extern "Renderer"} Renderer() returns (name: string)
    method {:extern "Choose"} Choose(what: Choice, title: string, folder: string, name: string, filters: seq<Filter>)
      returns (r: Result<seq<string>, Error>)
  }
}
