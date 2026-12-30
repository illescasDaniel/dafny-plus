// A program as most are: Desktop.Start, functions that the page calls, a menu, an icon next to the clock, and a question before it closes.
// Its page (web/whole.html) does what a user does, with the hands of PressExterns.cs, and says what happened. It ends itself.
module Whole {
  import opened Std.Wrappers
  import opened Plus.Http.Message
  import opened Plus.Desktop
  import Plus.DesktopRules
  import Plus.Http.Handling
  import opened Notes
  import Plus.Json

  const Counted := Cell("counted", Nats(), 0)
  const MayClose := Cell("may close", Bools(), false)

  function {:call} Greet(name: string): Task<string> { if name == "" then Stop("Who?") else Done("Hello, " + name + "!") }

  function {:call} Turn(notes: seq<Note>): Task<seq<Note>> { Done(seq(|notes|, i requires 0 <= i < |notes| => notes[|notes| - 1 - i])) }

  function {:call} Count(more: nat): Task<nat> { Counted.Change((n: nat) => n + more) }

  // Writes a text, reads it again, and deletes the file.
  function {:call} Keep(name: string, text: string): Task<string> {
    OwnFolder("plus-desktop-whole").Then((folder: string) =>
    WriteText(folder + "/" + name, text).Then((_: ()) =>
    ReadText(folder + "/" + name).Then((there: string) =>
    DeleteFile(folder + "/" + name).As(there))))
  }

  function {:call} Missing(): Task<string> { ReadText("/there/is/no.txt") }
  function {:call} Rename(title: string): Task<()> { SetTitle(title) }
  function {:call} Page(): Task<string> { Evaluate("document.title").Map((json: Json.Json) => Json.Write(json)) }
  function {:call} {:name "graphics"} HasGraphics(): Task<bool> { Graphics().Map((g: DesktopRules.Graphics) => true) }
  function {:call} {:name "notify"} Announce(): Task<string> {
    Notify("A title & more", "Text \"with\" <b>signs</b>\nand 'lines'").As("shown").Else((why: string) => Done(why))
  }
  function {:call} Site(path: string): Task<string> {
    AskTheSite(Request(GET, path, "", [], [], "")).Map((r: Response) => r.BodyText().GetOr("?"))
  }
  function {:call} Time(): Task<bool> { Wait(20).Then((_: ()) => Now()).Map((t: int) => t > 1_700_000_000_000) }
  function {:call} {:name "hide"} HideIt(): Task<()> { Hide() }
  function {:call} {:name "show"} ShowIt(): Task<()> { Show() }
  function {:call} {:name "open"} OpenAnother(): Task<()> { OpenWindow(Options("Another", width := 300, height := 200), "/another.html") }
  function {:call} Allow(): Task<()> { MayClose.Write(true) }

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
}

module RunWhole {
  import opened Plus.Desktop
  import Plus.DesktopRules
  import Std.BoundedInts
  import opened Std.Wrappers
  import opened Whole
  import opened WholeDerived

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
