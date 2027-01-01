module PageEvents {
  import opened Plus.Ui
  import opened Std.Wrappers
  import H = Plus.Html
  import Plus.Json
  import Plus.Sort
  import Plus.Text
  import S = Plus.Schema

  function Draft(use: Hooks): Html {
    var draft := use.State("draft", "nothing");
    Input(draft.value).Id("draft").OnInput((text: string) => draft.Set(text))
  }

  function Added(a: int, b: int): int { a + b }
  // A function in it that uses both inputs.
  function Row(n: int, chosen: int, extra: int): Html { P(Str(n) + ":" + Str(Added(chosen, extra))) }
  function Rows(all: seq<int>, chosen: int, extra: int): seq<Html> {
    Each(all, (n: int) => Row(n, Added(chosen, extra), extra))
  }

  // A mistake: two states with one name. Dafny does not see it, and the page has to.
  function Clash(use: Hooks): Html { P(use.State("same", "").value + Str(|use.State("same", [7]).value|)) }

  // What scripts for browsers, such as Playwright, find by roles and labels: see e2e/.
  datatype Friend = Friend(name: string, age: nat)
  function FriendSchema(): S.Schema<Friend> {
    S.Object2("Friend", S.Required("name", S.Strings(), (x: Friend) => x.name), S.Required("age", S.Nats(), (x: Friend) => x.age), (name, age) => Friend.Friend(name, age))
  }

  function Friends(use: Hooks): Html {
    var friends := use.Load("friends", Fetch("/api/friends", S.ListOf(FriendSchema())));
    Section([
      H2("Friends"),
      match friends
      case Loading => P("Loading").Role("status")
      case Refused(why) => P(why).Role("alert")
      case Ready(all) => Table([Thead([Tr([Th("Name"), Th("Age")])]), Tbody(Each(all, (one: Friend) => Tr([Td(one.name), Td(Str(one.age))])))]),
      Button("Load again").OnClick(use.Reload("friends")),
      NewFriend(use, use.Reload("friends")),
      Invited(use.State("left", ["Ana", "Ben", "Cleo"])),
      Others(use),
      Scripts(use)
    ])
  }

  function NewFriend(use: Hooks, done: Do): Html {
    var name, size, note := use.State("name", ""), use.State("size", "S"), use.State("note", "");
    var day, problem, sent := use.State("day", ""), use.State("problem", ""), use.State("sent", 0);
    var send := Post("/api/friends", FriendSchema(), Friend.Friend(name.value, |note.value|), S.Anything())
      .Then((_: Json.Json) => sent.Change((n: int) => n + 1).And(name.Set("")).And(done)).Else((why: string) => problem.Set(why));
    Div([
      Form([
        Label("Name").With([Input().Bind(name).Needed()]),
        Label("Note").With([TextArea().Bind(note)]),
        Label("Birthday").With([Input().Kind("date").Bind(day)]),
        Fieldset([Legend("Size"), Choose("S", size), Choose("L", size)]),
        Submit("Save").Disabled(name.value == "")
      ]).Says("New friend").OnSubmit(send),
      P(size.value + " " + day.value + " " + Str(sent.value) + " " + problem.value).TestId("said")
    ])
  }

  function Choose(one: string, size: State<string>): Html {
    Label(one).With([Checkbox(size.value == one).Kind("radio").Name("size").OnTick((on: bool) => if on then size.Set(one) else Skip)])
  }

  function Invited(left: State<seq<string>>): Html {
    Ul(Each(left.value, (one: string) =>
      Li(one).Key(one).With([Button("Remove " + one).OnClick(left.Change((all: seq<string>) => Sort.Where(all, (other: string) => other != one)))]))).Says("To invite")
  }

  function Others(use: Hooks): Html {
    var visits := use.Saved("visits", S.Nats(), 0);
    var greeting := use.State("greeting", "");
    Div([
      Button("Visit").OnClick(visits.Change((n: nat) => n + 1)), Span(Str(visits.value) + " visits"),
      Button("Greet").OnClick(Call("greet", S.Strings(), "Ana", S.Strings()).Then((text: string) => greeting.Set(text))), Span(greeting.value).TestId("greeting"),
      Button("Copy").OnClick(Copy("copied text"))
    ])
  }

  // What is in EventScripts.js, there and back.
  function Scripts(use: Hooks): Html {
    var drawn, picked := use.State("drawn", ""), use.State("picked", "");
    Div([
      Div().Id("chart").OnShow(Script("draw", S.ListOf(S.Ints()), [3, 1, 2], NoValue()))
        .Listen("picked", (event: Event) => ReadAs(event.text, S.Ints()).Then((n: int) => picked.Set("bar " + Str(n)))),
      Span(picked.value).TestId("picked"),
      Button("Count bars").OnClick(Script("count", S.Strings(), "#chart i", S.Ints()).Then((n: int) => drawn.Set(Str(n) + " bars")).Else((m: string) => drawn.Set(m))),
      Button("Break").OnClick(Script("broken", NoValue(), (), S.Ints()).As(()).Else((m: string) => drawn.Set(m))),
      Button("Nobody").OnClick(Script("toString", NoValue(), (), S.Ints()).As(()).Else((m: string) => drawn.Set(m))),
      Span(drawn.value).TestId("drawn")
    ])
  }

  // Names out of an answer, whose last text has a character of two units; limits after the value; and many tasks at once.
  function Odd(use: Hooks): Html {
    var n, rows := use.State("n", 0), use.State("rows", ["r1", "r2", "r3", "r4"]);
    var names := match S.OfText(S.ListOf(S.Strings()), "[\"em\", \"lang\", \"click\", \"circle\", \"\U{1F600}\"]") case Success(it) => it case Failure(_) => [];
    Div([
      Input("150").Kind("range").Attr("max", "200").Id("range"), Input("1.5").Kind("range").Attr("step", "0.5").Id("steps"),
      Select(if n.value == 0 then "zz" else "", [Choice("all", ""), Choice("a", "a")]).Id("blank"),
      Svg("0 0 9 9", [Draw("foreignObject").Class("inside").Id("foreign")] + if |names| == 5 && Named(names[3]) then [Draw(names[3]).Id("circle")] else []),
      if |names| == 5 && Named(names[0]) && Named(names[1]) && Named(names[2])
      then Other(names[0]).Attr(names[1], "de").Id("named").With([Span("named")]).Listen(names[2], (_: Event) => n.Change((k: int) => k + 1)) else Nothing,
      Button("many").Id("many").OnClick(All(seq(20000, _ => n.Change((k: int) => k + 1)))),
      Span(Str(n.value)).Id("n"),
      Ul(Each(rows.value, (row: string) => Li().Key(row).With([Input().Id(row).OnKey("Escape", rows.Set(["r1", "r3", "r2", "r4"]))]))).Id("list")
    ])
  }

  predicate Named(name: string) { H.IsName(name) }

  function App(use: Hooks): Html {
    var tick := use.State("tick", false);
    var lazy := use.State("lazy", "");
    var bound := use.State("bound", "");
    var loud := use.State("loud", "");
    var choice := use.State("choice", "b");
    var beats := use.State("beat", 0);
    var sizes := use.State("sizes", 0);
    var others := use.State("others", 0);
    var open := use.State("open", false);
    var count := beats.Change((n: int) => n + 1);
    // The same word for a timer and an event, and the event twice.
    var asks := use.Every("beat", 50, count) && use.On("beat", (_: Event) => sizes.Change((n: int) => n + 1)) && use.On("beat", (_: Event) => others.Change((n: int) => n + 1));
    Div([
      Checkbox().Id("tick").BindTick(tick), Span(if tick.value then "yes" else "no").Id("ticked"),
      Checkbox(true).Id("stays"),   // nobody listens, so it stays as the view says
      Input(lazy.value).Id("lazy").OnChange((text: string) => lazy.Set(text)).Title(Str(beats.value)), Span(lazy.value).Id("lazily"),
      Input().Id("bound").Bind(bound), Span(bound.value).Id("boundly"),
      Input(loud.value).Id("loud").OnInput((text: string) => loud.Set(Text.ToUpperAscii(text))),
      Input("fixed").Id("fixed"),
      Select(choice.value, [Choice("a", "a"), Choice("b", "b"), Choice("c", "c")]).Id("choice").OnChange((text: string) => choice.Set(text)), Span(choice.value).Id("chosen"),
      Span(if asks && beats.value > 2 then "often" else "").Id("beats"),
      Span(Str(sizes.value) + " " + Str(others.value)).Id("sizes"),
      Button("open").Id("open").OnClick(open.Set(true).Then((_: ()) => use.At("d").State("draft", "nothing").Set("preset")).And(Focus("draft"))),
      if open.value then Draft(use.At("d")) else Nothing,
      Link("notes", "/notes?a=1").Id("notes"),
      Button("next").Id("next").OnClick(Go("?a=2")),
      Span(use.path).Id("path"),
      Button("clash").Id("clash").OnClick(open.Set(false).And(use.At("clash").State("same", "").Set("text"))),
      if "text" == bound.value then Clash(use.At("clash")) else Nothing,
      Div(Rows([1, 2], sizes.value, others.value)).Id("rows"),
      Friends(use.At("friends")),
      Odd(use.At("odd"))
    ])
  }
}
