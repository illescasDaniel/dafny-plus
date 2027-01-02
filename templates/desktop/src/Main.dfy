module Main_ {
  import opened ListCalls
  import ListCallsDerived
  import opened Plus.Desktop
  import opened Plus.DesktopRules
  import opened Std.Wrappers

  function Menu(): seq<Item> {
    [Submenu("File", [Item("Export…", ExportNotes().As(()), key := "Ctrl+E"), Line, Command(Quit)]),
     Submenu("Edit", [Command(Undo), Command(Redo), Line, Command(Cut), Command(Copy), Command(Paste), Command(SelectAll)])]
  }

  method Main()
    decreases *
  {
    Start(Options("Notes", width := 480, height := 640), ListCallsDerived.Calls(), page := "web/dist", menu := Menu(),
          endsWithin := Some(1_000));   // what calls still do a second after the window is closed is cut
  }
}
