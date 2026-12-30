// A program as most are: Desktop.Start, functions that the page calls, a menu, an icon next to the clock, and a question before it closes.
// Its page (web/whole.html) does what a user does, with the hands of PressExterns.cs, and says what happened. It ends itself.
module Whole {
  import opened Std.Wrappers
  import Std.BoundedInts
  import opened Plus.Http.Message
  import opened Plus.Desktop
  import Plus.DesktopRules
  import Plus.Http.Handling
  import opened Notes
  import opened NotesDerived
  import Plus.Json
  import Plus.Schema

  const Counted := Cell("counted", Nats(), 0)
  const MayClose := Cell("may close", Bools(), false)

  function Greet(name: string): Task<string> { if name == "" then Stop("Who?") else Done("Hello, " + name + "!") }

  function Turn(notes: seq<Note>): Task<seq<Note>> { Done(seq(|notes|, i requires 0 <= i < |notes| => notes[|notes| - 1 - i])) }

  function Count(more: nat): Task<nat> { Counted.Change((n: nat) => n + more) }

  // Writes a text, reads it again, and deletes the file.
  function Keep(text: string): Task<string> {
    OwnFolder("plus-desktop-whole").Then((folder: string) =>
    WriteText(folder + "/kept.txt", text).Then((_: ()) =>
    ReadText(folder + "/kept.txt").Then((there: string) =>
    DeleteFile(folder + "/kept.txt").As(there))))
  }

  function Calls(): seq<Function> {
    [Call("greet", Strings(), Strings(), Greet),
     Call("turn", ListOf(NoteSchema()), ListOf(NoteSchema()), Turn),
     Call("count", Nats(), Nats(), Count),
     Call("keep", Strings(), Strings(), Keep),
     Call("missing", Nothing(), Strings(), (_: ()) => ReadText("/there/is/no.txt")),
     Call("rename", Strings(), Nothing(), (title: string) => SetTitle(title)),
     Call("page", Nothing(), Strings(), (_: ()) => Evaluate("document.title").Map((json: Json.Json) => Json.Write(json))),
     Call("graphics", Nothing(), Bools(), (_: ()) => Graphics().Map((g: DesktopRules.Graphics) => true)),
     Call("notify", Nothing(), Strings(), (_: ()) => Notify("A title & more", "Text \"with\" <b>signs</b>\nand 'lines'").As("shown").Else((why: string) => Done(why))),
     Call("site", Strings(), Strings(), (path: string) =>
       AskTheSite(Request(GET, path, "", [], [], "")).Map((r: Response) => r.BodyText().GetOr("?"))),
     Call("time", Nothing(), Bools(), (_: ()) => Wait(20).Then((_: ()) => Now()).Map((t: nat) => t > 1_700_000_000_000)),
     Call("hide", Nothing(), Nothing(), (_: ()) => Hide()),
     Call("show", Nothing(), Nothing(), (_: ()) => Show()),
     Call("allow", Nothing(), Nothing(), (_: ()) => MayClose.Write(true))]
  }

  function Menu(): seq<Item> {
    [Submenu("Things", [
       Item("Count", Count(10).Then((n: nat) => Tell("counted", Json.Number(n, 0))), key := "Ctrl+K", name := "count"),
       Line,
       Submenu("More", [Item("Tick", Mark("tick", checked := true), name := "tick", checked := Some(false)),
                        Item("Off", Tell("off", Json.Null), name := "off", enabled := false)]),
       Item("Turn off", Mark("count", enabled := false)),
       Command(DesktopRules.Quit)]),
     Submenu("Edit", [Command(DesktopRules.SelectAll), Command(DesktopRules.Cut), Command(DesktopRules.Copy), Command(DesktopRules.Paste), Command(DesktopRules.Undo)]),
     Item("Single", Tell("single", Json.Null))]
  }

  // The user chooses something: what PressExterns.cs does. And a request with no other answer.
  class Hands extends Handling.Handler {
    constructor () {}
    method Handle(request: Request) returns (response: Response)
      decreases *
    {
      if request.path == "/said" { print request.BodyText().GetOr("?"), "\n"; return EmptyResponse(204); }
      if request.path != "/press" { return TextResponse(200, "the site at " + request.path); }
      var given := request.Parameters().GetOr([]);
      if |given| != 3 { return NotFoundResponse(); }
      var done := Press(given[0].1, given[1].1, given[2].1);
      return TextResponse(200, done);
    }
  }

  method {:extern "Live.PressExterns", "Press"} Press(how: string, window: string, item: string) returns (done: string)

  function Look(request: Request): Option<Task<Response>> {
    if request.path == "/looked" then Some(Counted.Read().Map((n: nat) => TextResponse(200, "seen " + Json.Write(Json.Number(n, 0))))) else None
  }

  method Run(icon: seq<BoundedInts.uint8>)
    decreases *
  {
    var hands := new Hands();
    Start(Options("Whole", width := 600, height := 400), Calls(), page := "web/whole", answer := Look, site := Some(hands), menu := Menu(),
          tray := Some(Tray(icon, "Whole program", [Item("Show", Show()), Command(DesktopRules.Quit)])), closing := Asks(MayClose.Read()));
    print "ok it asked before it closed\n";
    // Closing only hides this one, and Quit ends it.
    Start(Options("Hidden", width := 300, height := 200), Calls(), "web/hidden", site := Some(hands),
          menu := [Submenu("Things", [Command(DesktopRules.Quit)])], tray := Some(Tray(icon, "Hidden program", [])), closing := Hides);
    print "ok it was hidden, and quit\nall fine\n";
  }
}
