// Plus.Desktop: windows that show a page, with the web view that the system has. Externs in Desktop*Externs.cs: WebKitGTK on Linux,
// WKWebView on macOS, WebView2 on Windows.
//
//   function Greet(name: string): Task<string> { Done("Hello " + name) }
//
//   method Main() decreases * {
//     Start(Options("Hello"), [Call("greet", Strings(), Strings(), Greet)]);
//   }
//
// The page is web/index.html, and `await dafny.greet("Ana")` in it calls the function. What a function wants done, such as a dialog or a
// file, is in the value that it returns: a Task. No port is open.
//
// Below that, for programs that want more: a Window, and any handler of Plus.Http.Handling behind its page.
module Plus.Desktop {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Http.Message
  import Assets = Http.Assets
  import Handling = Http.Handling
  import Clock
  import Console
  import Env
  import Files
  import Format
  import Json
  import Rules = DesktopRules
  import Schema
  import Shared
  import Text
  import Utf8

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
    devTools: bool := false,       // the inspector of the web view, in its context menu
    webgpu: bool := false,         // the page needs WebGPU. WebKitGTK has none, so on Linux the Chrome, Chromium or Edge of the user shows it
    // `width` and `height` are for a screen with so much room, such as (1920, 1080): on another one the window is as much larger or smaller. See Fitted in Plus.DesktopRules.
    screen: Option<(nat, nat)> := None)

  datatype Page =
    // The answers of a handler. The window starts at `path`.
    | Served(handler: Handling.Handler, path: string := "/")
    // A server that is running already, such as "http://127.0.0.1:8080/".
    | At(url: string)

  // For dialogs: Filter("Pictures", ["png", "jpg"]). Without any, all files are shown.
  datatype Filter = Filter(name: string, extensions: seq<string>)

  // ---------------------------------------------------------------- tasks

  // What a program wants done, as a value: it does nothing by itself, and Dafny can prove things about it. See `Asks` at the end.
  //
  //   function Save(text: string): Task<bool> {
  //     ChooseNewFile("notes.txt").Then((path: Option<string>) =>
  //     if path.None? then Done(false) else WriteText(path.value, text).As(true))
  //   }
  //
  // A codatatype with one constructor, for the reasons of Plus.Plans.
  codatatype Task<T> = Task(state: State<T>, next: Returned -> Task<T>)
  {
    // Goes on with what this ends in. After a Stop, nothing goes on.
    function Then<U>(after: T -> Task<U>): Task<U> {
      match state
      case Ended(value) => after(value)
      case Stopped(message) => Stop(message)
      case Asking(question) => Task(Asking(question), (reply: Returned) => next(reply).Then(after))
    }

    // Goes on with another task, whatever this one ends in.
    function And<U>(next: Task<U>): Task<U> { Then((_: T) => next) }

    // Ends in this value instead.
    function As<U>(value: U): Task<U> { Map((_: T) => value) }

    function Map<U>(make: T -> U): Task<U> {
      match state
      case Ended(value) => Done(make(value))
      case Stopped(message) => Stop(message)
      case Asking(question) => Task(Asking(question), (reply: Returned) => next(reply).Map(make))
    }

    // Goes on when this one stops, with why it did.
    function Else(after: string -> Task<T>): Task<T> {
      match state
      case Ended(value) => Done(value)
      case Stopped(message) => after(message)
      case Asking(question) => Task(Asking(question), (reply: Returned) => next(reply).Else(after))
    }
  }

  // Success, or why the task stopped. Not a member of Task: its type would have itself in it, and the compiler for native programs never ends.
  function Try<T>(task: Task<T>): Task<Result<T, string>> {
    match task.state
    case Ended(value) => Done(Success(value))
    case Stopped(message) => Done(Failure(message))
    case Asking(question) => Task(Asking(question), (reply: Returned) => Try(task.next(reply)))
  }

  datatype State<T> = Ended(value: T) | Stopped(message: string) | Asking(question: Question)

  // What a task can ask for. Rather use the functions below, which know what the reply is.
  datatype Question =
    | AskChoice(what: Choice, title: string, folder: string, name: string, filters: seq<Filter>)
    | AskToRead(path: string)
    | AskWhetherThere(path: string)
    | AskToWrite(path: string, bytes: seq<uint8>)
    | AskToDelete(path: string)
    | AskFolder(name: string)
    | AskToTell(name: string, value: Json.Json)
    | AskPage(expression: string)
    | AskGraphics
    | AskWindow(change: Change)
    | AskToOpen(options: Options, path: string)
    | AskToMark(item: string, enabled: bool, checked: bool)
    | AskToNotify(title: string, text: string)
    | AskToBrowse(url: string)
    | AskSite(request: Request)
    | AskMemory(cell: string)
    | AskToKeep(cell: string, seen: Option<string>, new_: string)
    | AskTime
    | AskNanoseconds
    | AskToWait(milliseconds: nat)
    | AskNothing

  datatype Change = Title(title: string) | Size(width: nat, height: nat) | Shaped(shape: Shape) | Minimized | InFront | Hidden | Closed

  datatype Returned =
    | IsNothing
    | IsPaths(paths: seq<string>)
    | IsBytes(bytes: seq<uint8>)
    | IsText(text: string)
    | IsJson(json: Json.Json)
    | IsGraphics(graphics: Rules.Graphics)
    | IsResponse(response: Response)
    | IsKept(value: Option<string>)
    | IsTime(time: int)
    | Failed(message: string)

  // The task that does nothing, and ends in this value.
  function Done<T>(value: T): Task<T> { Task(Ended(value), (_: Returned) => Done(value)) }

  // The task that ends here, and why: for the page, the promise of the call fails with this message. That of a menu is shown to the user.
  function Stop<T>(message: string): Task<T> { Task(Stopped(message), (_: Returned) => Stop(message)) }

  function Ask<T>(question: Question, next: Returned -> Task<T>): Task<T> { Task(Asking(question), next) }

  function Wrong<T>(reply: Returned): Task<T> { Stop(if reply.Failed? then reply.message else "a reply to another question") }

  function AskOnly(question: Question): Task<()> {
    Ask(question, (reply: Returned) => if reply.IsNothing? then Done(()) else Wrong(reply))
  }

  // The task for every item, in order, with all the results.
  function ForEach<A, B>(items: seq<A>, task: A -> Task<B>): Task<seq<B>> { ForEachFrom(items, task, 0, []) }

  function ForEachFrom<A, B>(items: seq<A>, task: A -> Task<B>, i: nat, done: seq<B>): Task<seq<B>>
    requires i <= |items|
    decreases |items| - i
  {
    if i == |items| then Done(done)
    else task(items[i]).Then((x: B) => Ask(AskNothing, (_: Returned) => ForEachFrom(items, task, i + 1, done + [x])))
  }

  // Dialogs of the system, which end when the user has chosen; `folder` is where they begin. No file, or None: the user changed their mind.
  function ChooseFiles(title: string := "", folder: string := "", filters: seq<Filter> := [], several: bool := true): Task<seq<string>> {
    Ask(AskChoice(Existing(several), title, folder, "", filters), (reply: Returned) => if reply.IsPaths? then Done(reply.paths) else Wrong(reply))
  }

  function ChooseFile(title: string := "", folder: string := "", filters: seq<Filter> := []): Task<Option<string>> {
    ChooseFiles(title, folder, filters, several := false).Map((paths: seq<string>) => First(paths))
  }

  function ChooseFolder(title: string := "", folder: string := ""): Task<Option<string>> {
    Ask(AskChoice(Folder, title, folder, "", []), (reply: Returned) => if reply.IsPaths? then Done(First(reply.paths)) else Wrong(reply))
  }

  // Where to write a file. The user was asked if there is one with this name already.
  function ChooseNewFile(name: string := "", title: string := "", folder: string := "", filters: seq<Filter> := []): Task<Option<string>> {
    Ask(AskChoice(New_, title, folder, name, filters), (reply: Returned) => if reply.IsPaths? then Done(First(reply.paths)) else Wrong(reply))
  }

  function First(paths: seq<string>): Option<string> { if paths == [] then None else Some(paths[0]) }

  function ReadBytes(path: string): Task<seq<uint8>> {
    Ask(AskToRead(path), (reply: Returned) => if reply.IsBytes? then Done(reply.bytes) else Wrong(reply))
  }

  // Whether there is a file or a folder.
  function IsThere(path: string): Task<bool> {
    Ask(AskWhetherThere(path), (reply: Returned) => if reply.IsPaths? then Done(reply.paths != []) else Wrong(reply))
  }

  function ReadText(path: string): Task<string> {
    ReadBytes(path).Then((bytes: seq<uint8>) =>
      match Utf8.Decode(bytes)
      case Success(text) => Done(text)
      case Failure(_) => Stop(path + " is no text in UTF-8."))
  }

  // The file is replaced as a whole, or stays as it was.
  function WriteBytes(path: string, bytes: seq<uint8>): Task<()> { AskOnly(AskToWrite(path, bytes)) }
  function WriteText(path: string, text: string): Task<()> { WriteBytes(path, Utf8.Encode(text)) }
  function DeleteFile(path: string): Task<()> { AskOnly(AskToDelete(path)) }

  // The folder of this program, as the method DataFolder.
  function OwnFolder(name: string): Task<string> {
    Ask(AskFolder(name), (reply: Returned) => if reply.IsText? then Done(reply.text) else Wrong(reply))
  }

  // An event for the pages of all windows: addEventListener("saved", event => event.detail).
  function Tell(name: string, value: Json.Json := Json.Null): Task<()> { AskOnly(AskToTell(name, value)) }

  // The value of an expression in JavaScript. Never put a text of somebody else into it: see Window.Evaluate.
  function Evaluate(expression: string): Task<Json.Json> {
    Ask(AskPage(expression), (reply: Returned) => if reply.IsJson? then Done(reply.json) else Wrong(reply))
  }

  function Graphics(): Task<Rules.Graphics> {
    Ask(AskGraphics, (reply: Returned) => if reply.IsGraphics? then Done(reply.graphics) else Wrong(reply))
  }

  // The window of the page that called, or for a menu the main one.
  function SetTitle(title: string): Task<()> { AskOnly(AskWindow(Title(title))) }
  function Resize(width: nat, height: nat): Task<()> { AskOnly(AskWindow(Size(width, height))) }
  function Reshape(shape: Shape): Task<()> { AskOnly(AskWindow(Shaped(shape))) }
  function Minimize(): Task<()> { AskOnly(AskWindow(Minimized)) }
  function Hide(): Task<()> { AskOnly(AskWindow(Hidden)) }
  // In front of the others, also when it was minimized or hidden.
  function Show(): Task<()> { AskOnly(AskWindow(InFront)) }
  // Without asking `closing`. When it is the main window, the program ends.
  function Close(): Task<()> { AskOnly(AskWindow(Closed)) }

  // Another window of this program, with the page at `path`. Ends when it is closed.
  function OpenWindow(options: Options, path: string := "/"): Task<()> { AskOnly(AskToOpen(options, path)) }

  // Changes an item of a menu, by its name.
  function Mark(item: string, enabled: bool := true, checked: bool := false): Task<()> { AskOnly(AskToMark(item, enabled, checked)) }

  // A message of the system, outside of the window. The user can have turned them off.
  function Notify(title: string, text: string := ""): Task<()> { AskOnly(AskToNotify(title, text)) }

  // Shows a web address or writes a mail, with the program that the user has for it.
  function Browse(url: string): Task<()> { AskOnly(AskToBrowse(url)) }

  // What the site of the program answers, such as one of Plus.Web with a database.
  function AskTheSite(request: Request): Task<Response> {
    Ask(AskSite(request), (reply: Returned) => if reply.IsResponse? then Done(reply.response) else Wrong(reply))
  }

  // The same as `fetch` in the page: Fetch(ListOf(NoteSchema()), GET, "/notes"). `json` is the body. What the site refuses stops the task, with
  // the `detail` in its answer, as Plus.Web writes it.
  function Fetch<T>(schema: Schema.Schema<T>, verb: Method, target: string, json: string := ""): Task<T> {
    var mark := Text.IndexOf(target, '?');
    var (path, query) := if mark.Some? then (target[..mark.value], target[mark.value + 1..]) else (target, "");
    var headers := if json == "" then [] else [("Content-Type", "application/json")];
    AskTheSite(Request(verb, path, query, headers, Utf8.Encode(json))).Then((response: Response) =>
      if !(200 <= response.status < 300) then Stop(DetailOf(response.BodyText().GetOr(""), response.status))
      else match Schema.OfBytes(schema, if response.body == [] then Utf8.Encode("null") else response.body)
        case Success(value) => Done(value)
        case Failure(error) => Stop(Schema.DescribeBytesError(error)))
  }

  function DetailOf(text: string, status: int): string {
    var none := "the site answers " + Format.Int(status);
    match Json.Parse(text)
    case Success(Object(fields)) => (match Json.Get(fields, "detail") case Some(String(detail)) => detail case _ => none)
    case _ => none
  }

  // Milliseconds since 1970, in UTC.
  function Now(): Task<int> { Ask(AskTime, (reply: Returned) => if reply.IsTime? then Done(reply.time) else Wrong(reply)) }

  // Of a clock that never goes back: for how long something takes.
  function Nanoseconds(): Task<int> { Ask(AskNanoseconds, (reply: Returned) => if reply.IsTime? then Done(reply.time) else Wrong(reply)) }

  function Wait(milliseconds: nat): Task<()> { AskOnly(AskToWait(milliseconds)) }

  // ---------------------------------------------------------------- what a program remembers

  // A value that all calls share, until the program ends: const Count := Cell("count", Nats(), 0).
  datatype Cell<!T> = Cell(name: string, schema: Schema.Schema<T>, initial: T)
  {
    function Read(): Task<T> { Ask(AskMemory(name), (reply: Returned) => if reply.IsKept? then Done(Of(reply.value)) else Wrong(reply)) }

    function Write(value: T): Task<()> { Change((_: T) => value).As(()) }

    // In one step, also when other calls change it at the same time: it starts again with their value then. Ends in the new one.
    function Change(step: T -> T): Task<T> {
      Ask(AskMemory(name), (reply: Returned) => if reply.IsKept? then Try(step, reply.value) else Wrong(reply))
    }

    function Try(step: T -> T, seen: Option<string>): Task<T> {
      var value := step(Of(seen));
      Task(Asking(AskToKeep(name, seen, Schema.ToText(schema, value))), (reply: Returned) =>
        if !reply.IsKept? then Wrong(reply) else if reply.value.None? then Done(value) else Try(step, reply.value))
    }

    function Of(text: Option<string>): T {
      if text.None? then initial else match Schema.OfText(schema, text.value) case Success(value) => value case Failure(_) => initial
    }
  }

  // ---------------------------------------------------------------- calls

  // A function that the page can call: `await dafny.NAME(input)`.
  datatype Function = Function(name: string, input: Schema.Shape, output: Schema.Shape, run: seq<uint8> -> Task<string>)
  {
    // The same from a text, for tests: input and answer are JSON.
    function answer(input: string): Task<string> { run(Utf8.Encode(input)) }
  }

  // The input is checked before the function sees it, and what is wrong with it goes back to the page.
  function Call<I, O>(name: string, input: Schema.Schema<I>, output: Schema.Schema<O>, run: I -> Task<O>): Function {
    Function(name, input.shape, output.shape, (json: seq<uint8>) =>
      match Schema.OfBytes(input, json)
      case Failure(error) => Stop(Schema.DescribeBytesError(error))
      case Success(value) => run(value).Map((x: O) => Schema.ToText(output, x)))
  }

  // For functions without an input: Call("quit", Nothing(), Nothing(), (_: ()) => Close()).
  function Nothing(): Schema.Schema<()> {
    Schema.As(Schema.Anything(), (_: Json.Json) => (), (_: ()) => Json.Null)
  }

  function Strings(): Schema.Schema<string> { Schema.Strings() }
  function Nats(): Schema.Schema<nat> { Schema.Nats() }
  function Ints(): Schema.Schema<int> { Schema.Ints() }
  function Bools(): Schema.Schema<bool> { Schema.Bools() }
  function ListOf<T>(schema: Schema.Schema<T>): Schema.Schema<seq<T>> { Schema.ListOf(schema) }
  function OptionOf<T>(schema: Schema.Schema<T>): Schema.Schema<Option<T>> { Schema.OptionOf(schema) }

  // ---------------------------------------------------------------- menus

  // `key` works in the whole window: "Ctrl+S", "Ctrl+Shift+S", "F11". Ctrl is Cmd on macOS. `name` is for Mark.
  datatype Item =
    | Item(title: string, task: Task<()>, key: string := "", name: string := "", enabled: bool := true, checked: Option<bool> := None)
    | Submenu(title: string, items: seq<Item>)
    | Command(command: Rules.Command)   // what each program has, in the words of the system: Command(Copy)
    | Line

  // At the top of the screen or next to the clock. A click on it does `clicked`, where the system has clicks there: not on all Linux desktops.
  datatype Tray = Tray(icon: seq<uint8>, tooltip: string, items: seq<Item>, clicked: Task<()> := Show())

  // What happens when the user closes the window. Close() in a task closes it without this.
  datatype Closing =
    | Closes
    // It is only hidden, and the tray stays: Show() brings it back. Quit still ends the program, and so does closing when there is no tray.
    | Hides
    // The window stays when the answer is false. For example: Asks(IsSaved)
    | Asks(may: Task<bool>)

  // The items one after the other, with how deep they are. The place in this list is how the system names them.
  function Flatten(items: seq<Item>, depth: nat := 0): seq<(Rules.Entry, Task<()>)>
    decreases items
  {
    if items == [] then []
    else
      var rest := Flatten(items[1..], depth);
      match items[0]
      case Item(title, task, key, name, enabled, checked) =>
        [(Rules.Entry(depth, Rules.IsItem, title, Rules.ReadKey(key), name, enabled, checked), task)] + rest
      case Submenu(title, inside) => [(Rules.Entry(depth, Rules.IsSubmenu, title), Done(()))] + Flatten(inside, depth + 1) + rest
      case Command(command) => [(Rules.Entry(depth, Rules.IsCommand(command), ""), Done(()))] + rest
      case Line => [(Rules.Entry(depth, Rules.IsLine, ""), Done(()))] + rest
  }

  // ---------------------------------------------------------------- a whole program

  // Shows a page and answers its calls, until the window is closed. When no window can be shown, or the web view ends by itself, it says so and ends the program with 1.
  //   `page`: the folder of the page, see [embed] in the documentation of the tool. `answer`: requests of the page that are no calls and no files.
  //   `site`: a handler for all others, such as one of Plus.Web with a database.
  //   `menu`: of the window, or on macOS at the top of the screen. `tray`: next to the clock.
  //   `closing`: what happens when the user closes the window.
  //   `closed`, `endsWithin`: for what still runs when the window is gone, see Window.Run. Code after this does not run when the limit ends the program.
  method Start(options: Options, calls: seq<Function> := [], page: string := "web", answer: Request -> Option<Task<Response>> := NoAnswer,
               site: Option<Handling.Handler> := None, menu: seq<Item> := [], tray: Option<Tray> := None, closing: Closing := Closes,
               closed: Option<Shared.Variable<bool>> := None, endsWithin: Option<nat> := None)
    decreases *
  {
    // `dafny-plus` asks for the types of the calls this way, before it builds the page.
    var types := Env.Get("PLUS_DESKTOP_TYPES");
    var ended: Result<(), string>;
    if types.Some? {
      ended := WriteTypes(types.value, Signatures(calls));
    } else {
      ended := Show_(options, calls, page, answer, site, menu, tray, closing, closed, endsWithin);
    }
    if ended.Failure? {
      var _ := Console.WriteErrorLine(options.title + ": " + ended.error);
      Env.Exit(1);
    }
  }

  function NoAnswer(request: Request): Option<Task<Response>> { None }

  function Signatures(calls: seq<Function>): seq<Rules.Signature> {
    seq(|calls|, i requires 0 <= i < |calls| => Rules.Signature(calls[i].name, calls[i].input, calls[i].output))
  }

  method WriteTypes(path: string, calls: seq<Rules.Signature>) returns (r: Result<(), string>) {
    var _ :- NoneIsWrong(calls);
    var written := Files.WriteText(path, Rules.TypesOf(calls));
    return written.MapFailure((error: Files.Error) => "the types cannot be written to " + path);
  }

  function NoneIsWrong(calls: seq<Rules.Signature>): Result<(), string> {
    var wrong := Rules.WrongNames(calls);
    if wrong == [] then Success(()) else Failure("two calls have this name, or it is none in JavaScript: " + wrong[0])
  }

  method Show_(options: Options, calls: seq<Function>, page: string, answer: Request -> Option<Task<Response>>,
               site: Option<Handling.Handler>, menu: seq<Item>, tray: Option<Tray>, closing: Closing,
               closed: Option<Shared.Variable<bool>>, endsWithin: Option<nat>) returns (r: Result<(), string>)
    decreases *
  {
    var _ :- NoneIsWrong(Signatures(calls));
    var files :- LoadPage(page);
    // A folder too high or too low would show "Not Found" in the window.
    if files != map[] && "index.html" !in files && site.None? && answer(Request(GET, "/", "", [], [])).None? {
      var other :| other in files;
      return Failure("there is no index.html in the folder of the page, \"" + page + "\", but for example " + other + ": see `page` of Start");
    }
    var window := New(options, site);
    var program := new Program(window, files, calls, answer);
    var ended := window.Run(Served(program), menu, tray, closing, calls, closed, endsWithin);
    return ended.MapFailure((error: Error) => Describe(error));
  }

  method LoadPage(page: string) returns (files: Result<Assets.Files, string>) {
    // While you work on the page, its own server has the files.
    var hasServer := HasPageServer();
    if hasServer { return Success(map[]); }
    files := Assets.Load(page);
  }

  // Behind the page of a window: calls, and for its requests the files of the page, then `answer`, and then the site.
  class Program extends Handling.Handler {
    const window: Window
    const files: Assets.Files
    const calls: seq<Function>
    const answer: Request -> Option<Task<Response>>

    constructor (window: Window, files: Assets.Files, calls: seq<Function>, answer: Request -> Option<Task<Response>>)
      ensures this.window == window && this.files == files && this.calls == calls && this.answer == answer
    {
      this.window, this.files, this.calls, this.answer := window, files, calls, answer;
    }

    // What `await dafny.NAME(input)` in the page ends with. All of it is JSON; the message of an error is a text.
    method Call(name: string, input: seq<uint8>) returns (r: Result<string, string>)
      decreases *
    {
      var call := Named(calls, name);
      if call.None? { return Failure("The program has no function " + name + "."); }
      r := Perform(this, call.value.run(input));
    }

    method Handle(request: Request) returns (response: Response)
      decreases *
    {
      var file := Assets.Answer(files, request);
      if file.Some? { return file.value; }
      var own := answer(request);
      if own.Some? {
        var said := Perform(this, own.value);
        return match said case Success(it) => it case Failure(message) => TextResponse(500, message);
      }
      response := Beyond(window, request);
    }
  }

  // Nothing of this program knew an answer: the server of the page while you work on it, and the site.
  method Beyond(window: Window, request: Request) returns (response: Response)
    decreases *
  {
    if request.verb in [GET, HEAD] {
      var found, status, contentType, body := PageRaw(request.path + (if request.query == "" then "" else "?" + request.query),
                                                      request.Header("Accept").GetOr(""));
      if found && status >= 0 {
        var said := Response(status, [("Content-Type", contentType), ("Cache-Control", "no-store")], body);
        if window.site.None? { return said; }
        // Such a server answers with its page when it does not know an address. Then the site may know it.
        if status == 200 && !("text/html" <= contentType && request.path != "/" && !Text.EndsWith(request.path, ".html")) { return said; }
        response := window.site.value.Handle(request);
        if response.status == 404 { return said; }
        return;
      }
    }
    if window.site.None? { return NotFoundResponse(); }
    response := window.site.value.Handle(request);
  }

  function Named(calls: seq<Function>, name: string): (r: Option<Function>)
    ensures r.Some? ==> r.value in calls && r.value.name == name
  {
    if calls == [] then None else if calls[0].name == name then Some(calls[0]) else Named(calls[1..], name)
  }

  // Does what the task asks for, one after the other, and gives it the replies.
  method Perform<T>(program: Program, task: Task<T>) returns (r: Result<T, string>)
    decreases *
  {
    var rest := task;
    while rest.state.Asking?
      decreases *
    {
      var reply := Answer(program, rest.state.question);
      rest := rest.next(reply);
    }
    return match rest.state case Ended(value) => Success(value) case Stopped(message) => Failure(message);
  }

  function Reply<T>(r: Result<T, Error>, make: T -> Returned): Returned {
    match r case Success(value) => make(value) case Failure(error) => Failed(Describe(error))
  }

  function ReplyOfFile<T>(r: Result<T, Files.Error>, make: T -> Returned): Returned {
    match r case Success(value) => make(value) case Failure(error) => Failed(Rules.DescribeFile(error))
  }

  method Answer(program: Program, question: Question) returns (reply: Returned)
    decreases *
  {
    var window := program.window;
    match question {
      case AskChoice(what, title, folder, name, filters) =>
        var r := window.native.Choose(what, title, folder, name, filters);
        reply := Reply(r, (paths: seq<string>) => IsPaths(paths));
      case AskToRead(path) =>
        var r := Files.ReadBytes(path);
        reply := ReplyOfFile(r, (bytes: seq<uint8>) => IsBytes(bytes));
      case AskWhetherThere(path) =>
        var isThere := Files.Exists(path);
        reply := IsPaths(if isThere then [path] else []);
      case AskToWrite(path, bytes) =>
        var r := Files.WriteBytes(path, bytes);
        reply := ReplyOfFile(r, (_: ()) => IsNothing);
      case AskToDelete(path) =>
        var r := Files.Delete(path);
        reply := ReplyOfFile(r, (_: ()) => IsNothing);
      case AskFolder(name) =>
        var r := DataFolder(name);
        reply := Reply(r, (folder: string) => IsText(folder));
      case AskToTell(name, value) => window.native.TellAll(Rules.TellScript(name, value)); reply := IsNothing;
      case AskPage(expression) =>
        var r := window.Evaluate(expression);
        reply := Reply(r, (json: Json.Json) => IsJson(json));
      case AskGraphics =>
        var r := window.Graphics();
        reply := Reply(r, (graphics: Rules.Graphics) => IsGraphics(graphics));
      case AskWindow(change) => window.Change(change); reply := IsNothing;
      case AskToOpen(options, path) =>
        var other := window.Another(options);
        var next := new Program(other, program.files, program.calls, program.answer);
        var r := other.Run(Served(next, path), calls := program.calls);
        reply := Reply(r, (_: ()) => IsNothing);
      case AskToMark(item, enabled, checked) => window.native.Mark(item, enabled, checked); reply := IsNothing;
      case AskToNotify(title, text) =>
        var r := window.Notify(title, text);
        reply := Reply(r, (_: ()) => IsNothing);
      case AskToBrowse(url) =>
        var ok := OpenInBrowser(url);
        reply := if ok then IsNothing else Failed("this cannot be shown in a browser: " + url);
      case AskSite(request) =>
        var response := Beyond(window, request);
        reply := IsResponse(response);
      case AskMemory(cell) =>
        var all := window.memory.Read();
        reply := IsKept(if cell in all then Some(all[cell]) else None);
      case AskToKeep(cell, seen, new_) =>
        var before := window.memory.Update((all: map<string, string>) =>
          var there := if cell in all then Some(all[cell]) else None;
          if there == seen then (all[cell := new_], None) else (all, there));
        reply := IsKept(before);
      case AskTime =>
        var now := Clock.UnixMilliseconds();
        reply := IsTime(now);
      case AskNanoseconds =>
        var clock := Clock.Monotonic();
        reply := IsTime(clock.nanoseconds);
      case AskToWait(milliseconds) => Clock.Sleep(milliseconds); reply := IsNothing;
      case AskNothing => reply := IsNothing;
    }
  }

  // What a window tells the program, but for requests.
  trait {:termination false} Events {
    // The page calls a function.
    method Called(name: string, input: seq<uint8>) returns (ok: bool, output: string)
      decreases *
    // An item was chosen, by its place in Flatten: those of the menu, then those of the tray. The one after all of them: a click on the tray.
    method Chosen(place: nat)
      decreases *
    // The user wants to close the window, or to quit.
    method MayClose(quits: bool) returns (yes: bool)
      decreases *
  }

  class Listener extends Events {
    const program: Program
    const tasks: seq<Task<()>>
    const closing: Closing

    constructor (program: Program, tasks: seq<Task<()>>, closing: Closing) {
      this.program, this.tasks, this.closing := program, tasks, closing;
    }

    method Called(name: string, input: seq<uint8>) returns (ok: bool, output: string)
      decreases *
    {
      var said := program.Call(name, input);
      return said.Success?, if said.Success? then said.value else said.error;
    }

    method Chosen(place: nat)
      decreases *
    {
      if place >= |tasks| { return; }
      var ended := Perform(program, tasks[place]);
      if ended.Failure? {
        program.window.native.Tell("if(window.__plusHere)alert(" + Json.WriteString(ended.error) + ")");
        var _ := Console.WriteErrorLine(ended.error);
      }
    }

    method MayClose(quits: bool) returns (yes: bool)
      decreases *
    {
      if closing.Closes? { return true; }
      if closing.Hides? {
        if quits { return true; }
        var isHidden := program.window.native.HideInTray();
        return !isHidden;
      }
      var ended := Perform(program, closing.may);
      return ended.Failure? || ended.value;   // a window that cannot be closed would be worse
    }
  }

  function Entries(items: seq<(Rules.Entry, Task<()>)>): seq<Rules.Entry> { seq(|items|, i requires 0 <= i < |items| => items[i].0) }
  function Tasks(items: seq<(Rules.Entry, Task<()>)>): seq<Task<()>> { seq(|items|, i requires 0 <= i < |items| => items[i].1) }

  // ---------------------------------------------------------------- windows

  method New(options: Options, site: Option<Handling.Handler> := None) returns (window: Window) {
    var native := NewNative(options);
    var memory := Shared.NewVariable(map[]);
    window := new Window(options, native, site, memory);
  }

  // One window, from New. Any thread can call its methods, those of the handler too. What changes the window does nothing when it is
  // closed, and is done when it opens if that is still to come.
  class Window {
    const options: Options
    const native: Native
    const site: Option<Handling.Handler>                      // for tasks, see AskTheSite
    const memory: Shared.Variable<map<string, string>>        // of all windows of the program: the cells of tasks, as JSON

    constructor (options: Options, native: Native, site: Option<Handling.Handler>, memory: Shared.Variable<map<string, string>>)
      ensures this.site == site && this.memory == memory
    {
      this.options, this.native, this.site, this.memory := options, native, site, memory;
    }

    // Another window of the same program.
    method Another(options: Options) returns (window: Window)
      ensures window.site == site && window.memory == memory
    {
      var native := NewNative(options);
      window := new Window(options, native, site, memory);
    }

    // Shows the window, and returns when it is closed. No handler of the page is running any more then, so one that never ends keeps this
    // from returning. The first call has to be on the first thread of the program, where Main is, and its end closes all other windows.
    // One from a handler opens another window next to it. A window can be opened once. `menu`, `tray` and `closing`: see Start.
    //   `calls`: what the pages of a handler can call, as with Start.
    //   `closed`: is true from when the window is gone, or could not be shown, so that handlers can look at it and end.
    //   `endsWithin`: milliseconds that handlers have from then on. When some still run after that, the program ends here, with 0 as its exit code, or with
    //     1 and a message when the web view ended by itself. Only for the first window.
    method Run(page: Page, menu: seq<Item> := [], tray: Option<Tray> := None, closing: Closing := Closes, calls: seq<Function> := [],
               closed: Option<Shared.Variable<bool>> := None, endsWithin: Option<nat> := None)
      returns (r: Result<(), Error>)
      decreases *
    {
      var wasRun;
      wasRun, r := RunUntilClosed(page, menu, tray, closing, calls);
      if closed.Some? { Shared.Write(closed.value, true); }
      if !wasRun { return; }
      var areOver := native.WaitForHandlers(endsWithin);
      if areOver { return; }
      if r.Failure? { var _ := Console.WriteErrorLine(options.title + ": " + Describe(r.error)); }
      Env.Exit(if r.Success? then 0 else 1);
    }

    // `wasRun`: false when the window was left as it is. It can be open from another Run then, and the caller be one of its handlers, which must not wait for itself.
    method RunUntilClosed(page: Page, menu: seq<Item>, tray: Option<Tray>, closing: Closing, calls: seq<Function>)
      returns (wasRun: bool, r: Result<(), Error>)
      decreases *
    {
      var trusted: seq<string> := [];
      for i := 0 to |options.origins| {
        var address := native.Address(options.origins[i]);
        var origin := Rules.TrustedOrigin(address);
        if origin.None? { return false, Failure(Other("this is not an origin, such as \"https://example.com\": " + options.origins[i])); }
        trusted := trusted + [origin.value];
      }
      var items := Flatten(menu);
      var tips := if tray.None? then [] else Flatten(tray.value.items);
      var wrong := Rules.WrongKeys(Entries(items + tips));
      if wrong != [] { return false, Failure(Other("this is no key, such as \"Ctrl+S\": " + wrong[0])); }
      // Calls and items do what they do with the same files and answers as the page has.
      var program: Program;
      if page.Served? && page.handler is Program { program := page.handler as Program; } else { program := new Program(this, map[], calls, NoAnswer); }
      var tasks := Tasks(items + tips) + (if tray.None? then [] else [tray.value.clicked]);
      var listener := new Listener(program, tasks, closing);
      var key := native.NewId();
      var extras := Extras(Entries(items), if tray.None? then None else Some(Rules.Sign(tray.value.icon, tray.value.tooltip, Entries(tips))),
                           listener, !closing.Closes?, key);
      match page {
        case Served(handler, path) =>
          var own := native.Origin();
          var guarded := new Rules.Guarded(own, handler);
          var origins := [own] + trusted;
          r := native.Run(own + (if "/" <= path then path else "/" + path), Some(guarded),
                          Rules.StartScript(own) + Rules.CallScript(key) + Rules.DownloadScript,
                          (url: string, byUser: bool) => Rules.Decide(origins, url, byUser), extras);
        case At(url) =>
          var address := native.Address(url);
          if Rules.OriginOf(address) == "" { return false, Failure(Other("this is not the address of a server: " + url)); }
          var origins := [Rules.OriginOf(address)] + trusted;
          r := native.Run(address, None, Rules.StartScript(""), (url: string, byUser: bool) => Rules.Decide(origins, url, byUser), extras);
      }
      wasRun := r != Failure(NotOpen);
    }

    method Change(change: Change) {
      match change {
        case Title(title) => SetTitle(title);
        case Size(width, height) => Resize(width, height);
        case Shaped(shape) => Reshape(shape);
        case Minimized => Minimize();
        case InFront => Focus();
        case Hidden => Hide();
        case Closed => Close();
      }
    }

    method Close() { native.Close(); }
    method SetTitle(title: string) { native.SetTitle(title); }
    method Resize(width: nat, height: nat) { native.Resize(width, height); }
    method Reshape(shape: Shape) { native.Reshape(shape); }
    method Minimize() { native.Minimize(); }

    // In front of the others, also when it was minimized or hidden. Some systems only let it blink.
    method Focus() { native.Focus(); }

    // The page goes on. Without a tray, only the program can bring the window back.
    method Hide() { native.Hide(); }

    // An item of the menu or the tray, by its name.
    method Mark(item: string, enabled: bool := true, checked: bool := false) { native.Mark(item, enabled, checked); }

    // A message of the system, outside of the window. The user can have turned them off, and nobody says so.
    method Notify(title: string, text: string := "") returns (r: Result<(), Error>) {
      var problem := native.Notify(title, text);
      return if problem == "" then Success(()) else Failure(Other(problem));
    }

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

  // ---------------------------------------------------------------- tests and proofs

  // How a task goes when the system gives these replies, and what it asked for: for tests, without a window and without files.
  //   var played := Play(Save("Milk"), (question: Question) => if question.AskChoice? then IsPaths(["/a.txt"]) else IsNothing);
  //   expect played.end == Success("saved") && |played.asked| == 2;
  datatype Played<T> = Played(end: Result<T, string>, asked: seq<Question>)

  function Play<T>(task: Task<T>, reply: Question -> Returned, steps: nat := 1000): Played<T> {
    match task.state
    case Ended(value) => Played(Success(value), [])
    case Stopped(message) => Played(Failure(message), [])
    case Asking(question) =>
      if steps == 0 then Played(Failure("it goes on"), [])
      else
        var rest := Play(task.next(reply(question)), reply, steps - 1);
        Played(rest.end, (if question.AskNothing? then [] else [question]) + rest.asked)
  }

  // Whatever the replies are, the task asks for nothing that breaks the rule. For example, that a page can write only where the user said,
  // or that a menu never deletes a file.
  greatest predicate AsksOnly<T(!new)>(task: Task<T>, rule: Question -> bool) {
    task.state.Asking? ==> (task.state.question.AskNothing? || rule(task.state.question)) && forall reply: Returned :: AsksOnly(task.next(reply), rule)
  }

  // A task with one question, such as those above.
  lemma AsksOnce<T(!new)>(task: Task<T>, rule: Question -> bool)
    requires task.state.Asking? ==> rule(task.state.question) && forall reply: Returned :: !task.next(reply).state.Asking?
    ensures AsksOnly(task, rule)
  {
  }

  // Tasks that follow a rule, one after the other, follow it too.
  greatest lemma AsksThen<T(!new), U(!new)>(task: Task<T>, after: T -> Task<U>, rule: Question -> bool)
    requires AsksOnly(task, rule) && forall x: T :: AsksOnly(after(x), rule)
    ensures AsksOnly(task.Then(after), rule)
  {
    if task.state.Asking? {
      forall reply: Returned ensures AsksOnly#[_k - 1](task.next(reply).Then(after), rule) { AsksThen#[_k - 1](task.next(reply), after, rule); }
    }
  }

  greatest lemma AsksMap<T(!new), U(!new)>(task: Task<T>, make: T -> U, rule: Question -> bool)
    requires AsksOnly(task, rule)
    ensures AsksOnly(task.Map(make), rule)
  {
    if task.state.Asking? {
      forall reply: Returned ensures AsksOnly#[_k - 1](task.next(reply).Map(make), rule) { AsksMap#[_k - 1](task.next(reply), make, rule); }
    }
  }

  greatest lemma AsksElse<T(!new)>(task: Task<T>, after: string -> Task<T>, rule: Question -> bool)
    requires AsksOnly(task, rule) && forall message: string :: AsksOnly(after(message), rule)
    ensures AsksOnly(task.Else(after), rule)
  {
    if task.state.Asking? {
      forall reply: Returned ensures AsksOnly#[_k - 1](task.next(reply).Else(after), rule) { AsksElse#[_k - 1](task.next(reply), after, rule); }
    }
  }

  // What a call does is what its function does, and nothing before that: an input that breaks the rules of the schema asks for nothing.
  lemma CallAsks<I(!new), O(!new)>(name: string, input: Schema.Schema<I>, output: Schema.Schema<O>, run: I -> Task<O>, text: string, rule: Question -> bool)
    requires forall value: I :: AsksOnly(run(value), rule)
    ensures AsksOnly(Call(name, input, output, run).answer(text), rule)
    ensures Schema.OfText(input, text).Failure? ==> Call(name, input, output, run).answer(text).state.Stopped?
  {
    var read := Schema.OfText(input, text);
    assert Schema.OfBytes(input, Utf8.Encode(text)) == (if read.Success? then Success(read.value) else Failure(Schema.NotValue(read.error))) by {
      Utf8.DecodeEncode(text);
    }
    var made := Call(name, input, output, run).answer(text);
    if read.Failure? {
      assert Schema.DescribeBytesError(Schema.NotValue(read.error)) == Schema.DescribeReadError(read.error);
      assert made == Stop(Schema.DescribeBytesError(Schema.NotValue(read.error)));
    } else {
      assert made == run(read.value).Map((x: O) => Schema.ToText(output, x));
      AsksMap(run(read.value), (x: O) => Schema.ToText(output, x), rule);
    }
  }

  // The function that a page gets is the one with that name: there is only one, as Start refuses others.
  lemma TheOnlyOne(calls: seq<Function>, i: nat)
    requires i < |calls| && Rules.WrongNames(Signatures(calls)) == []
    ensures Named(calls, calls[i].name) == Some(calls[i])
  {
    var all := Signatures(calls);
    assert forall j | 0 <= j < |calls| :: all[j].name == calls[j].name;
    NamedIsFirst(calls, i);
  }

  lemma NamedIsFirst(calls: seq<Function>, i: nat)
    requires i < |calls| && forall j | 0 <= j < i :: calls[j].name != calls[i].name
    ensures Named(calls, calls[i].name) == Some(calls[i])
  {
    if i > 0 {
      assert calls[0].name != calls[i].name;
      NamedIsFirst(calls[1..], i - 1);
    }
  }

  // ---------------------------------------------------------------- externs

  method {:extern "Plus.DesktopExterns", "DataFolder"} FolderRaw(name: string) returns (folder: string, problem: string)
  // From the server of the page, while `dafny-plus dev` runs. Not there in a program that was built.
  method {:extern "Plus.DesktopExterns", "HasPageServer"} HasPageServer() returns (hasServer: bool)
  method {:extern "Plus.DesktopExterns", "Page"} PageRaw(target: string, accept: string)
    returns (found: bool, status: int, contentType: string, body: seq<uint8>)
  datatype Choice = Existing(several: bool) | Folder | New_
  // `key`: what a message of the page begins with when it is a call, see Rules.CallScript.
  datatype Extras = Extras(menu: seq<Rules.Entry>, tray: Option<Rules.Sign>, events: Events, asks: bool, key: string)

  method {:extern "Plus.DesktopExterns", "New"} {:axiom} NewNative(options: Options) returns (native: Native)
  method {:extern "Plus.DesktopExterns", "OpenInBrowser"} OpenRaw(url: string) returns (ok: bool)

  // What a Window is made of. Nothing for programs.
  class {:extern "Native"} Native {
    // The origin of the pages of a handler, which is not the same on all systems.
    method {:extern "Origin"} Origin() returns (origin: string)
    // The address as browsers write it, or "".
    method {:extern "Address"} Address(url: string) returns (address: string)
    // Runs `start` before the scripts of the page, asks `decide` before the window goes anywhere, and the handler for all below Origin().
    // Returns when the window is closed; handlers can still run then. NotOpen: it was run before.
    method {:extern "Run"} Run(url: string, handler: Option<Handling.Handler>, start: string, decide: (string, bool) -> Rules.Decision,
                                   extras: Extras)
      returns (r: Result<(), Error>)
      decreases *
    // After Run. False: some still run after so many milliseconds, which only count for the first window.
    method {:extern "WaitForHandlers"} WaitForHandlers(atMost: Option<nat>) returns (areOver: bool)
    method {:extern "Close"} Close()
    method {:extern "SetTitle"} SetTitle(title: string)
    method {:extern "Resize"} Resize(width: nat, height: nat)
    method {:extern "Reshape"} Reshape(shape: Shape)
    method {:extern "Minimize"} Minimize()
    method {:extern "Focus"} Focus()
    method {:extern "Hide"} Hide()
    // False, and still there, when the user could not get it back.
    method {:extern "HideInTray"} HideInTray() returns (ok: bool)
    method {:extern "Mark"} Mark(item: string, enabled: bool, checked: bool)
    method {:extern "Notify"} Notify(title: string, text: string) returns (problem: string)
    method {:extern "Tell"} Tell(script: string)
    // The same for all windows that are open.
    method {:extern "TellAll"} TellAll(script: string)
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
