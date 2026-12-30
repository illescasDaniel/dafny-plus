// What the page and the menu can ask the program for. `dafny-plus derive src` writes the list of these, and Calls.page.derived.dfy,
// with which the page calls them.
module JarsCalls {
  import opened JarsModel
  import opened JarsModelDerived
  import opened Plus.Desktop
  import opened Plus.DesktopRules
  import opened Std.Wrappers
  import Plus.Path
  import Plus.Rows
  import S = Plus.Schema

  // None until the file was read.
  const Memory := Cell("book", OptionOf(BookSchema()), None)

  function OwnFile(): Task<string> { OwnFolder("jars").Map((folder: string) => Path.Join(folder, "jars.json")) }

  function {:call} Open(): Task<Book> {
    Memory.Read().Then((book: Option<Book>) => if book.Some? then Done(book.value) else FromFile())
  }

  function FromFile(): Task<Book> {
    OwnFile().Then((path: string) =>
    IsThere(path).Then((isThere: bool) =>
    if !isThere then Remember(Fresh) else ReadText(path).Then((text: string) =>
    match S.OfText(BookSchema(), text)
    case Success(book) => Remember(book)
    // Nothing is written then, so nobody loses what is in there.
    case Failure(error) => Stop(path + " is not as this program wrote it: " + S.DescribeReadError(error)))))
  }

  function Remember(book: Book): Task<Book> {
    Memory.Change((before: Option<Book>) => if before.Some? then before else Some(book)).Map((now: Option<Book>) => now.GetOr(book))
  }

  // A change of the book, in memory and in the file.
  function Keep(step: Book -> Book): Task<Book> {
    Open().Then((_: Book) =>
    Memory.Change((book: Option<Book>) => if book.Some? then Some(step(book.value)) else None).Then((book: Option<Book>) =>
    Write(book.GetOr(Fresh), 10)))
  }

  // Two changes at once can write in any order. So each looks afterwards whether the file has the newest book, and writes again if not.
  function Write(book: Book, times: nat): Task<Book>
    decreases times
  {
    OwnFile().Then((path: string) =>
    WriteText(path, S.ToText(BookSchema(), book)).Then((_: ()) =>
    Memory.Read().Then((now: Option<Book>) =>
    if times == 0 || now == Some(book) || now.None? then Done(book) else Write(now.value, times - 1))))
  }

  function {:call} Add(entry: NewEntry): Task<Book> {
    Keep((book: Book) => book.(entries := Added(book.entries, entry))).Then((book: Book) =>
    if HasEmptied(book, entry) then Notify("The jar for " + Name(entry.jar) + " is empty", "Until next month, or until you put something in.")
      .Else((_: string) => Done(())).As(book)      // not every desktop shows messages, and the entry is written either way
    else Done(book))
  }

  // Whether this entry took the last of it.
  function HasEmptied(book: Book, entry: NewEntry): bool {
    var month := if |entry.day| >= 7 then entry.day[..7] else entry.day;
    var spent, fill := Spent(book.entries, month, entry.jar), FillOf(book.fills, entry.jar);
    fill <= spent < fill + entry.cents
  }

  function {:call} Remove(id: nat): Task<Book> { Keep((book: Book) => book.(entries := Removed(book.entries, id))) }

  function {:call} Refill(jar: Jar, cents: nat): Task<Book> { Keep((book: Book) => book.(fills := Filled(book.fills, jar, cents))) }

  // ---------------------------------------------------------------- the menu

  const Tables := [Filter("Tables", ["csv"])]

  function Export(): Task<()> {
    ChooseNewFile("jars.csv", filters := Tables).Then((path: Option<string>) =>
    if path.None? then Done(())
    else Open().Then((book: Book) => WriteText(path.value, Rows.Write(EntrySchema(), book.entries))))
  }

  function Import(): Task<()> {
    ChooseFile(filters := Tables).Then((path: Option<string>) =>
    if path.None? then Done(()) else ReadText(path.value).Then((text: string) =>
    match Rows.Read(EntrySchema(), text)
    case Success(entries) => Keep((book: Book) => book.(entries := Merged(book.entries, entries))).And(Tell("changed"))
    case Failure(error) => Stop(Path.FileName(path.value) + ": " + Rows.Describe(error))))
  }

  function Menu(): seq<Item> {
    [Submenu("File", [Item("New entry", Tell("new"), key := "Ctrl+N"), Line,
                      Item("Import…", Import(), key := "Ctrl+O"), Item("Export…", Export(), key := "Ctrl+E"), Line, Command(Quit)]),
     Submenu("Edit", [Command(Undo), Command(Redo), Line, Command(Cut), Command(Copy), Command(Paste), Command(SelectAll)]),
     Submenu("View", [Command(FullScreen)])]
  }
}
