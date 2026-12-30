// The page. A view is a function of its state: when the state changes, the page shows what the function says then.
module TodoPage {
  import opened Plus.Ui
  import opened Plus.Css
  import opened TodoModel
  import opened TodoModelDerived
  import S = Plus.Schema

  function App(use: Hooks): Html {
    var things := use.Saved("things", S.ListOf(ThingSchema()), []);   // still there when the page is opened again
    var text := use.State("text", "");
    var add := things.Change((all: seq<Thing>) => Added(all, text.value)).And(text.Set(""));
    Div([
      Body([
        H1("To do").Style(Heading),
        Form([
          Input().Bind(text).Hint("Something new").Says("What is to do?").Style(Field),
          Submit("Add").Disabled(text.value == "").Style(Action)
        ]).OnSubmit(add).Style(Line),
        if things.value == [] then P("Nothing yet. Write the first thing above.")
        else Ul(Each(things.value, (thing: Thing) => ThingItem(thing, things.slot))).Style(List),
        Rest(things)
      ]).Style(Column)
    ]).Style(Sheet)
  }

  // A part of a page is a function too, with whatever it needs. A `Slot` changes a state.
  function ThingItem(thing: Thing, things: Slot<seq<Thing>>): Item {
    Li().With([
      Label().With([
        Checkbox(thing.done).OnTick((_: bool) => things.Change((all: seq<Thing>) => Toggled(all, thing.id))),
        if thing.done then Span(thing.text).Style(Struck) else Span(thing.text)
      ])
    ]).Key(Str(thing.id))
  }

  function Rest(things: State<seq<Thing>>): Html {
    var open, all := |Open(things.value)|, |things.value|;
    Footer([
      Span(if all == 0 then "" else if open == 0 then "All done" else Str(open) + " of " + Str(all) + " left"),
      if open == all then Nothing else Button("Clear what is done").OnClick(things.Change(Open)).Style(Action)
    ]).Style(Line)
  }

  // ---------------------------------------------------------------- how it looks

  const Ink := "light-dark(#17265c, #dfe6ff)"
  const Paper := "light-dark(#eaf0fb, #101a3d)"
  const Marker := "light-dark(#ffd43b, #8a6a00)"

  const Sheet := Look([
    Set("color-scheme", "light dark"), Color(Ink), Background(Paper), MinHeight("100vh"), Font("ui-rounded, 'Hiragino Maru Gothic ProN', Quicksand, system-ui, sans-serif"),
    FontSize("1.125rem"), LineHeight("1.6")])
  const Column := Look([MaxWidth("30rem"), Margin("0 auto"), Padding("4rem 1.5rem"), Narrow(480, [Padding("1.5rem 1rem")])])
  const Heading := Look([Margin("0 0 1rem"), FontSize("2.75rem"), LineHeight("1.1"), LetterSpacing("-0.02em")])
  const Line := Look([Display("flex"), Gap("0.75rem"), AlignItems("center"), JustifyContent("space-between")])
  const Field := Look([
    Flex("1"), MinWidth("0"), Font("inherit"), FontSize("inherit"), Color("inherit"), Padding("0.4rem 0"), Background("transparent"),
    Border("0"), Set("border-bottom", "2px solid currentColor"), Radius("0"), Outline("none"), Focused([Set("border-bottom-color", Marker)])])
  const Action := Look([
    Font("inherit"), FontSize("1rem"), Color(Paper), Background(Ink), Border("0"), Radius("0.5rem"), Padding("0.5rem 1rem"), Cursor("pointer"),
    Focused([Outline("3px solid " + Marker), Set("outline-offset", "2px")]), Off([Opacity("0.4"), Cursor("default")])])
  const List := Look([
    ListStyle("none"), Margin("1.5rem 0"), Padding("0"), Inside("label", [Display("flex"), Gap("0.75rem"), Padding("0.35rem 0"), Cursor("pointer")]),
    Inside("input", [Width("1.1rem"), Set("accent-color", Ink)])])
  // As with a marker pen.
  const Struck := Look([Background("linear-gradient(transparent 38%, " + Marker + " 38% 70%, transparent 70%)")])
}
