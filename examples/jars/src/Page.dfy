// The page in the window: six jars on a shelf, and what was taken out of them. A view is a function of its state.
module JarsPage {
  import opened Std.Wrappers
  import opened Plus.Ui
  import opened Plus.Css
  import opened JarsModel
  import L = JarsLooks
  import Program = JarsCallsPage
  import Date = Plus.Date

  function App(use: Hooks): Html {
    var today := use.Load("today", Today());
    var book := use.Load("book", Program.Open());
    Div([
      match (today, book)
      case (Ready(day), Ready(all)) => Month(use, day, all)
      case (_, Refused(message)) => Body([H1("Jars cannot be opened"), P(message), Button("Try again").OnClick(use.Reload("book")).Style(L.Action)]).Style(L.Room)
      case _ => Nothing
    ]).Style(L.Kitchen)
  }

  function Month(use: Hooks, today: Date.Date, book: Book): Html {
    var month := use.State<nat>("month", MonthOf(today.year, today.month));
    var chosen := use.State<Option<Jar>>("jar", None);
    var problem := use.State("problem", "");
    var code := MonthCode(month.value);
    // What the menu of the window says.
    if use.On("changed", (_: Event) => use.Reload("book")) && use.On("new", (_: Event) => Focus("what")) then
      var all, spent := FillOfAll(book.fills), SpentInAll(book.entries, code);
      Body([
        Header([
          Div([
            Button("‹").Says("The month before").OnClick(month.Change((m: nat) => if m == 0 then 0 else m - 1)).Style(L.Arrow),
            H1(MonthName(month.value)).Style(L.Heading),
            Button("›").Says("The next month").OnClick(month.Change((m: nat) => m + 1)).Style(L.Arrow)
          ]).Style(L.Row),
          P().With([Strong(Money(all - spent)), Span(" left of " + Money(all))]).Style(if spent > all then L.Over else L.Plain)
        ]).Style(L.Top),
        Section(Each(AllJars, (jar: Jar) => JarOnShelf(jar, FillOf(book.fills, jar), Spent(book.entries, code, jar), chosen.value == Some(jar), chosen.slot))).Style(L.Shelf),
        match chosen.value
        case Some(jar) => TakeOut(use, jar, DayFor(today, month.value), FillOf(book.fills, jar), problem.slot)
        case None => P("Choose a jar to take something out of it.").Style(L.Hint),
        if problem.value == "" then Nothing else P(problem.value).Role("alert").Style(L.Over),
        Taken(use, Shown(book.entries, code, chosen.value), problem.slot)
      ]).Style(L.Room)
    else Nothing
  }

  // Today, or in another month its first day.
  function DayFor(today: Date.Date, month: nat): string {
    if MonthOf(today.year, today.month) == month then Date.FormatDate(today) else MonthCode(month) + "-01"
  }

  // The newest first.
  function Shown(entries: seq<Entry>, month: string, jar: Option<Jar>): seq<Entry> {
    if entries == [] then []
    else
      var last := entries[|entries| - 1];
      (if last.In(month) && (jar.None? || jar == Some(last.jar)) then [last] else []) + Shown(entries[..|entries| - 1], month, jar)
  } by method {
    var shown := [];
    for i := 0 to |entries|
      invariant shown == Shown(entries[..i], month, jar)
    {
      assert entries[..i + 1][..i] == entries[..i];
      if entries[i].In(month) && (jar.None? || jar == Some(entries[i].jar)) { shown := [entries[i]] + shown; }
    }
    assert entries[..|entries|] == entries;
    return shown;
  }

  // Does what the program says and `after` when that went well, or shows what went wrong.
  function Ask(use: Hooks, problem: Slot<string>, task: Task<Book>, after: Do := Skip): Do {
    task.Then((_: Book) => use.Reload("book").And(problem.Set("")).And(after)).Else((why: string) => problem.Set(why))
  }

  // ---------------------------------------------------------------- the jars

  function JarOnShelf(jar: Jar, fill: nat, spent: nat, isChosen: bool, chosen: Slot<Option<Jar>>): Html {
    var left := fill - spent;
    Button().With([
      Glass(jar, Level(fill, spent, 84)),
      Strong(Name(jar)).Style(L.LabelName),
      Span(if left >= 0 then Money(left) else Money(-left) + " over").Style(if left >= 0 then L.LabelAmount else L.LabelOver)
    ]).Key(Name(jar)).Attr("aria-pressed", if isChosen then "true" else "false")
      .OnClick(if isChosen then chosen.Set(None) else chosen.Set(Some(jar)).And(Focus("what"))).Style(L.OnShelf).Style(if isChosen then L.Lifted else L.Plain)
  }

  // 100 by 128. What is in the jar stands on its floor, at 120.
  function Glass(jar: Jar, level: nat): Html
    requires level <= 84
  {
    Svg("0 0 100 128", [
      Draw("clipPath", [Draw("rect").Attr("x", "18").Attr("y", "28").Attr("width", "64").Attr("height", "92").Attr("rx", "12")]).Id("inside"),
      Draw("rect").Attr("x", "14").Attr("y", "24").Attr("width", "72").Attr("height", "100").Attr("rx", "16").Style(L.GlassLook),
      Draw("rect").Attr("x", "18").Attr("y", Str(120 - level)).Attr("width", "64").Attr("height", Str(level)).Attr("clip-path", "url(#inside)")
        .Attr("fill", L.Colour(jar)).Style(L.Content),
      Draw("path").Attr("d", "M24 38v58").Style(L.Shine),
      Draw("rect").Attr("x", "20").Attr("y", "6").Attr("width", "60").Attr("height", "16").Attr("rx", "4").Style(L.Lid)
    ]).Attr("aria-hidden", "true").Style(L.Picture)
  }

  // ---------------------------------------------------------------- one jar

  function TakeOut(use: Hooks, jar: Jar, day: string, fill: nat, problem: Slot<string>): Html {
    var what, amount := use.State("what", ""), use.State("amount", "");
    var take := match Cents(amount.value)
      case Some(cents) =>
        if what.value == "" || |what.value| > 60 then problem.Set("Say in a few words what it was for.")
        else Ask(use, problem, Program.Add(NewEntry(day, jar, cents, what.value)), what.Set("").And(amount.Set("")).And(Focus("what")))
      case None => problem.Set("The amount is a number such as 12.50.");
    Div([
      Form([
        Input().Id("what").Bind(what).Hint("What for?").Says("What for?").Style(L.Field).Style(L.Wide),
        Input().Bind(amount).Hint("12.50").Says("Amount").Attr("inputmode", "decimal").Style(L.Field).Style(L.Amount),
        Submit("Take out of " + Name(jar)).Disabled(what.value == "" || amount.value == "").Style(L.Action)
      ]).OnSubmit(take).Style(L.Line),
      Label("Each month I put in ").With([
        Input(Money(fill)).OnChange((text: string) =>
          if text in ["0", "0.00", "0,00", ""] then Ask(use, problem, Program.Refill(jar, 0))
          else match Cents(text)
            case Some(cents) => Ask(use, problem, Program.Refill(jar, cents))
            case None => problem.Set("The amount is a number such as 300.")).Style(L.Field).Style(L.Amount)
      ]).Style(L.Quiet)
    ]).Key(Name(jar)).Style(L.Card)
  }

  // ---------------------------------------------------------------- what was taken

  function Taken(use: Hooks, entries: seq<Entry>, problem: Slot<string>): Html {
    if entries == [] then P("Nothing taken out yet.").Style(L.Quiet)
    else Ul(Each(entries, (entry: Entry) =>
      Li().With([
        Span(if |entry.day| == 10 then entry.day[8..] else "").Style(L.Day),
        Span("").Style(L.Dot(entry.jar)).Title(Name(entry.jar)),
        Span(entry.what).Style(L.Wide),
        Span(Money(entry.cents)).Style(L.Number),
        Button("Put back").Says("Put back " + entry.what).OnClick(Ask(use, problem, Program.Remove(entry.id))).Style(L.Small)
      ]).Key(Str(entry.id)).Style(L.Line))).Style(L.List)
  }
}

module JarsLooks {
  import opened Plus.Css
  import opened JarsModel

  // Beetroot, gherkin, blueberry, tomato, honey and plum.
  function Colour(jar: Jar): string {
    match jar case Home => "#a3345c" case Food => "#7f9a35" case Travel => "#4a5fae" case Health => "#d95338" case Fun => "#e9a51c" case Gifts => "#7b4b94"
  }

  const Ink := "light-dark(#12333b, #e3eff0)"
  const Tile := "light-dark(#dbe7e8, #0e2329)"
  const Paper := "light-dark(#ffffff, #17343c)"
  const Wood := "light-dark(#12333b, #2c5a64)"
  const Faint := "light-dark(#4f6b72, #9bb4b9)"

  const Kitchen := Look([
    Set("color-scheme", "light dark"), Color(Ink), Background(Tile), MinHeight("100vh"), Font("Optima, Candara, 'Gill Sans', 'Noto Sans', sans-serif"),
    FontSize("1.0625rem"), LineHeight("1.5"), Set("user-select", "none"), Cursor("default")])
  const Room := Look([MaxWidth("60rem"), Margin("0 auto"), Padding("1.5rem 2rem 3rem")])
  const Row := Look([Display("flex"), AlignItems("center"), Gap("0.5rem")])
  const Top := Look([Display("flex"), AlignItems("center"), JustifyContent("space-between"), FlexWrap("wrap"), Gap("0 2rem"), Inside("p", [Margin("0"), FontSize("1.25rem")])])
  const Heading := Look([Margin("0"), FontSize("2rem"), LineHeight("1.2"), FontWeight("600"), MinWidth("15rem"), TextAlign("center")])
  const Plain := Look([])
  const Over := Look([Color("light-dark(#b3261e, #ff9d8f)")])
  const Ring := Focused([Outline("3px solid #e9a51c"), Set("outline-offset", "2px")])
  const Arrow := Look([
    Font("inherit"), FontSize("1.75rem"), LineHeight("1"), Width("2.5rem"), Height("2.5rem"), Color("inherit"), Background("transparent"), Border("0"), Radius("50%"),
    Hover([Background(Paper)]), Ring])

  const Shelf := Look([
    Display("grid"), GridColumns("repeat(6, 1fr)"), Gap("0.5rem"), Margin("1.5rem 0"), Padding("0.75rem 0.5rem 0"), Set("border-bottom", "14px solid " + Wood), Radius("4px")])
  const OnShelf := Look([
    Display("grid"), Set("justify-items", "center"), Position("relative"), Padding("0"), Font("inherit"), Color("inherit"), Background("transparent"), Border("0"),
    Radius("1rem"), Transition("transform 160ms ease-out"), Hover([Transform("translateY(-3px)")]), Ring, Still([Transition("none")])])
  const Lifted := Look([Transform("translateY(-10px)"), Hover([Transform("translateY(-10px)")])])
  const Picture := Look([Width("100%"), MaxWidth("8.5rem"), Display("block")])
  const GlassLook := Look([Set("fill", "light-dark(#f7fcfc, #1b3f48)"), Set("stroke", "light-dark(#a9c4c8, #3f6f7a)"), Set("stroke-width", "2")])
  const Content := Look([Transition("y 500ms ease-in-out, height 500ms ease-in-out"), Still([Transition("none")])])
  const Shine := Look([Set("stroke", "#ffffff"), Set("stroke-width", "4"), Set("stroke-linecap", "round"), Opacity("0.45"), Set("fill", "none")])
  const Lid := Look([Set("fill", Wood)])
  // A label of paper, stuck on the glass.
  const LabelName := Look([
    Position("absolute"), Set("top", "44%"), Background("#fffdf6"), Shadow("0 0 0 1px rgb(18 51 59 / 0.25)"), Color("#12333b"), Padding("0.05rem 0.6rem 1.55rem"), MinWidth("5.25rem"), Radius("2px"),
    Set("box-sizing", "border-box"), LineHeight("1.5"), FontSize("1rem")])
  const LabelAmount := Look([Position("absolute"), Set("top", "calc(44% + 1.45rem)"), Color("#12333b"), Set("font-variant-numeric", "tabular-nums")])
  const LabelOver := Look([Position("absolute"), Set("top", "calc(44% + 1.45rem)"), Color("#b3261e"), FontSize("0.9375rem"), Set("font-variant-numeric", "tabular-nums")])

  const Hint := Look([Color(Faint), Margin("1.5rem 0"), TextAlign("center")])
  const Card := Look([Background(Paper), Radius("0.5rem"), Padding("1rem 1.25rem"), Margin("0 0 1.5rem")])
  const Line := Look([Display("flex"), AlignItems("center"), Gap("0.75rem")])
  const Field := Look([
    Font("inherit"), FontSize("inherit"), Color("inherit"), Background("transparent"), Border("0"), Set("border-bottom", "2px solid " + Faint), Radius("0"), Padding("0.3rem 0"),
    MinWidth("0"), Outline("none"), Focused([Set("border-bottom-color", "#e9a51c")])])
  const Wide := Look([Flex("1"), MinWidth("0"), Overflow("hidden"), Set("text-overflow", "ellipsis")])
  const Amount := Look([Width("6rem"), TextAlign("right"), Set("font-variant-numeric", "tabular-nums")])
  const Action := Look([
    Font("inherit"), FontSize("1rem"), Color("light-dark(#ffffff, #0e2329)"), Background("light-dark(#12333b, #cfe4e6)"), Border("0"), Radius("0.4rem"), Padding("0.5rem 1rem"), Ring, Off([Opacity("0.4")])])
  const Quiet := Look([Color(Faint), FontSize("1rem"), Margin("0.75rem 0 0"), Display("block")])

  const List := Look([ListStyle("none"), Margin("0"), Padding("0"), Inside("li", [Padding("0.4rem 0")]), Inside("li + li", [Set("border-top", "1px solid light-dark(#c2d4d6, #234650)")])])
  const Day := Look([Width("1.5rem"), Color(Faint), Set("font-variant-numeric", "tabular-nums")])
  const Number := Look([Set("font-variant-numeric", "tabular-nums")])
  const Small := Look([
    Font("inherit"), FontSize("0.9375rem"), Color(Faint), Background("transparent"), Border("0"), Radius("0.3rem"), Padding("0.15rem 0.4rem"),
    Hover([Color("light-dark(#b3261e, #ff9d8f)"), TextDecoration("underline")]), Ring])

  function Dot(jar: Jar): Looks { Look([Width("0.75rem"), Height("0.75rem"), Radius("50%"), Background(Colour(jar))]) }
}
