// The pages that the tests try.
module PageViews {
  import opened Std.Wrappers
  import opened Plus.Ui
  import Date = Plus.Date
  import S = Plus.Schema
  import Texts = Plus.Text
  import Css = Plus.Css

  function All(use: Hooks): Html {
    match Texts.SplitBy(use.path, (c: char) => c in "?#")[0]
    case "/counter" => Counter(use)
    case "/todos" => Todos(use)
    case "/size" => Size(use)
    case "/keys" => Keys(use)
    case "/names" => Div([Names(use), Send()])
    case "/program" => Program(use)
    case "/script" => Drawing(use)
    case "/clock" => Clock(use)
    case "/hello" => Hello(use)
    case "/looks" => Looks_(use)
    case "/day" => Day(use)
    case "/here" => Here(use)
    case "/two" => Two(use)
    case "/opens" => Opens(use)
    case "/beats" => Beats(use)
    case "/rows" => Rows(use)
    case "/removes" => Removes(use)
    case "/person" => PersonForm(use)
    case "/plain" => Plain(use)
    case "/events" => Events(use)
    case "/moves" => Moves(use)
    case "/gone" => Gone(use)
    case "/shown" => Shown(use)
    case "/pace" => Pace(use)
    case "/deep/names" => Deep(use)
    case "/more" => MoreMenu(use)
    case _ => Div([H1("Pages"), Link("Counter", "/counter"), Link("Clock", "/clock")])
  }

  function Counter(use: Hooks): Html {
    var count := use.State("count", 0);
    Button("Clicked " + Str(count.value) + " times").OnClick(count.Set(count.value + 1))
  }

  datatype Todo = Todo(id: int, text: string, done: bool)

  function Todos(use: Hooks): Html {
    var todos := use.State("todos", []);
    var draft := use.State("draft", "");
    var next := use.State("next", 0);
    var add := todos.Change((all: seq<Todo>) => all + [Todo(next.value, draft.value, false)]).And(next.Set(next.value + 1)).And(draft.Set(""));
    Div([
      Form([Input().Bind(draft).Hint("What to do"), Submit("Add").Disabled(draft.value == "")]).OnSubmit(add),
      Ul(Each(todos.value, (todo: Todo) => Li().Key(Str(todo.id)).With([
        Label("").With([Checkbox(todo.done).OnTick((on: bool) => todos.Change((all: seq<Todo>) => Ticked(all, todo.id, on))), Span(todo.text)]),
        Button("Remove").OnClick(todos.Change((all: seq<Todo>) => Without(all, todo.id)))
      ]))),
      P(Str(Left(todos.value)) + " of " + Str(|todos.value|) + " left")
    ])
  }

  function Ticked(all: seq<Todo>, id: int, on: bool): seq<Todo> { if all == [] then [] else [if all[0].id == id then all[0].(done := on) else all[0]] + Ticked(all[1..], id, on) }
  function Without(all: seq<Todo>, id: int): seq<Todo> { if all == [] then [] else (if all[0].id == id then [] else [all[0]]) + Without(all[1..], id) }
  function Left(all: seq<Todo>): nat { if all == [] then 0 else (if all[0].done then 0 else 1) + Left(all[1..]) }

  function Size(use: Hooks): Html {
    var size := use.State("size", "m");
    Div([Select(size.value, [Choice("Small", "s"), Choice("Middle", "m"), Choice("Large", "l")]).Says("Size").OnChange((one: string) => size.Set(one)), P("It is " + size.value)])
  }

  // A menu that closes at a click anywhere else.

  // isInside: the click that the window is about to hear was in the menu or on its button.
  datatype Popup = Closed | Open(isInside: bool)
  {
    function Pressed(): Popup { if Open? then Closed else Open(true) }                     // for its button
    function Touched(): Popup { if Open? then Open(true) else Closed }                     // for the menu, beside its items
    function AfterClick(): Popup { if Open? && isInside then Open(false) else Closed }     // for the window
  }

  lemma ClicksCloseWhatTheyShould()
    ensures Closed.Pressed().AfterClick() == Open(false) == Open(false).Touched().AfterClick()
    ensures Open(false).Pressed().AfterClick() == Closed == Open(false).AfterClick()
  {
  }

  function MoreMenu(use: Hooks): Html {
    var popup := use.State("more", Closed);
    var _ := use.On("click", (_: Event) => popup.Change((now: Popup) => now.AfterClick()));
    Div([
      Button("More").OnClick(popup.Change((now: Popup) => now.Pressed())),
      if popup.value.Open? then Div([P("What else?"), Button("Delete").OnClick(popup.Set(Closed))]).Role("menu").OnClick(popup.Change((now: Popup) => now.Touched()))
      else Nothing
    ])
  }

  // Two of the same, each with its own state.
  function Two(use: Hooks): Html { Div([Counter(use.At("left")).Id("left"), Counter(use.At("right")).Id("right")]) }

  // What is not shown yet can get a value, and what is no longer shown forgets its own.
  function Opens(use: Hooks): Html {
    var open := use.State("open", false);
    Div([
      Button("open").OnClick(open.Set(true).Then((_: ()) => use.At("in").State("draft", "empty").Set("preset"))),
      Button("close").OnClick(open.Set(false)), Button("again").OnClick(open.Set(true)),
      if open.value then P(use.At("in").State("draft", "empty").value) else Nothing
    ])
  }

  // A timer and an event with the same name, and an event that two listen to.
  function Beats(use: Hooks): Html {
    var a, b, c := use.State("a", 0), use.State("b", 0), use.State("c", 0);
    var asks := use.Every("x", 100, a.Change((n: int) => n + 1)) && use.On("x", (_: Event) => b.Change((n: int) => n + 1)) && use.On("x", (_: Event) => c.Change((n: int) => n + 2));
    P(if asks then Str(a.value) + " " + Str(b.value) + " " + Str(c.value) else "")
  }

  // Rows that are made again only when they change.
  function Rows(use: Hooks): Html {
    var todos := use.State("todos", [Todo(0, "Buy milk", false), Todo(1, "Sleep", false)]);
    Ul(Each(todos.value, (todo: Todo) => Cached(Row, (todo, todos.slot))))
  }

  function Row(it: (Todo, Slot<seq<Todo>>)): Item {
    var (todo, todos) := it;
    Li().Key(Str(todo.id)).With([Label(todo.text).With([Checkbox(todo.done).OnTick((on: bool) => todos.Change((all: seq<Todo>) => Ticked(all, todo.id, on)))])])
      .Class("row").Class(if todo.done then "done" else "open")
  }

  // One that says when it goes wrong, and one that does not.
  function Removes(use: Hooks): Html {
    var problem := use.State("problem", "");
    Div([Button("Remove").OnClick(Delete("/x").Else((message: string) => problem.Set(message))), Button("Remove quietly").OnClick(Delete("/x")), P(problem.value)])
  }

  function Keys(use: Hooks): Html {
    var said := use.State("said", "");
    var say := (more: string) => said.Change((s: string) => s + more);
    Input(said.value).Id("field").OnKey("Enter", say("e")).OnKey("Escape", say("x")).OnKey("Enter", say("!"))
  }

  datatype {:json} Person = Person(name: string, age: nat)
  function PersonSchema(): S.Schema<Person> {
    S.Object2("Person", S.Required("name", S.Strings(), (p: Person) => p.name), S.Required("age", S.Nats(), (p: Person) => p.age), (name, age) => Person(name, age))
  }

  function Names(use: Hooks): Html {
    var names := use.Load("names", Fetch("/api/names", S.ListOf(S.Strings())));
    Div([
      match names
      case Loading => P("Please wait")
      case Ready(all) => Ul(Each(all, (name: string) => Li(name)))
      case Refused(message) => P("No: " + message),
      Button("Again").OnClick(use.Reload("names"))
    ])
  }

  function Send(): Html { Button("Send").OnClick(Post("/api/names", PersonSchema(), Person("Cleo", 3), S.Strings()).As(())) }

  function Program(use: Hooks): Html {
    var result := use.State("result", 0);
    Div([Button("Double").OnClick(Call("double", S.Ints(), 21, S.Ints()).Then((n: int) => result.Set(n))), P(Str(result.value))])
  }

  function Drawing(use: Hooks): Html {
    var width := use.State("width", 0);
    Div([Button("Draw").OnClick(Script("draw", S.ListOf(S.Ints()), [3, 1], S.Ints()).Then((n: int) => width.Set(n))), P(Str(width.value))])
  }

  function Clock(use: Hooks): Html {
    var seconds := use.State("seconds", 0);
    var isOn := use.State("on", true);
    var network := use.State("network", "");
    var hears := use.On("offline", (_: Event) => network.Set("There is no network"));
    Div([P(Str(seconds.value)), Button("Stop").OnClick(isOn.Set(false)), if hears then P(network.value) else Nothing])
      .Class(if isOn.value && use.Every("tick", 1000, seconds.Change((n: int) => n + 1)) then "on" else "off")
  }

  function Day(use: Hooks): Html {
    var time := use.Load("now", Now());
    P(match time case Ready(milliseconds) => Date.FormatUnix(milliseconds) case _ => "")
  }

  // The day where the user is.
  function Here(use: Hooks): Html {
    var day := use.Load("today", Today());
    P(match day case Ready(date) => Date.FormatDate(date) case _ => "")
  }

  // A form that the browser looks at before it is sent.
  function PersonForm(use: Hooks): Html {
    var name, mail, age := use.State("name", ""), use.State("mail", ""), use.State("age", "");
    var sent, isSure, size := use.State("sent", 0), use.State("sure", false), use.State("size", "");
    Div([
      Form([
        Input().Bind(name).Hint("Name").Needed(), Input().Bind(mail).Hint("Mail").Kind("email"), Input().Bind(age).Hint("Age").Kind("number").Attr("min", "18").Attr("max", "120"),
        Label("I am sure").With([Checkbox().BindTick(isSure).Needed()]),
        Label("Small").With([Radio(size, "s")]), Label("Large").With([Radio(size, "l")]),
        Submit("Save"), Submit("Save as it is").Attr("formnovalidate", "")
      ]).OnSubmit(sent.Change((n: int) => n + 1)),
      P("Saved " + Str(sent.value) + " times")
    ])
  }

  function Radio(size: State<string>, value: string): Html {
    Checkbox(size.value == value).Kind("radio").Name("size").Needed().OnTick((on: bool) => size.Set(value))
  }

  // Forms without a button, with one field and with two.
  function Plain(use: Hooks): Html {
    var sent := use.State("sent", 0);
    Div([
      Form([Input().Hint("Alone"), Checkbox().Says("Box")]).OnSubmit(sent.Change((n: int) => n + 1)),
      Form([Input().Hint("First"), Input().Hint("Second")]).OnSubmit(sent.Change((n: int) => n + 10)),
      Form([Input().Hint("Off"), Submit("Send").Disabled()]).OnSubmit(sent.Change((n: int) => n + 100)),
      P("Sent " + Str(sent.value))
    ])
  }

  // Says all that happens to its fields, in the order in which it does.
  function Events(use: Hooks): Html {
    var log := use.State("log", "");
    var say := (more: string) => log.Change((s: string) => s + more + " ");
    var kept, text := use.State("kept", ""), use.State("text", "");
    Div([
      Input(text.value).Id("a").OnFocus(say("focus")).OnInput((more: string) => text.Set(more).And(say("input:" + more))).OnChange((text: string) => say("change:" + text)).OnBlur(say("blur")),
      Input(kept.value).Id("b").OnChange((text: string) => kept.Set(text + "!")),
      Input("fixed").Id("c").Attr("readonly", ""),
      Input().Id("d"),
      Label("box").With([Checkbox().Id("e").OnClick(say("click")).OnTick((on: bool) => say(if on then "on" else "off"))]),
      Button("next").OnFocus(say("next")).OnClick(say("clicked")),
      P(if use.On("keydown", (event: Event) => say("key:" + event.key)) then log.value else "").Id("log"),
      P(kept.value).Id("kept")
    ])
  }

  // What is clicked is somewhere else as soon as the field before it loses the focus, and at the end it is gone.
  function Moves(use: Hooks): Html {
    var n, rows := use.State("n", 0), use.State("rows", ["one", "two"]);
    Div([
      if n.value % 2 == 1 then P("It is done") else Nothing,
      Input().Id("field").OnBlur(n.Change((n: int) => n + 1).And(rows.Set(["zero", "two", "one"]))),
      Ul(Each(rows.value, (row: string) => Li().Key(row).With([Button(row).OnClick(rows.Set([row]))])))
    ])
  }

  // A field that is taken away while somebody is in it, one that moves then, and addresses that a browser writes in another way.
  function Gone(use: Hooks): Html {
    var isOpen, rows, log := use.State("open", true), use.State("rows", ["one", "two", "three"]), use.State("log", "");
    var say := (more: string) => log.Change((all: string) => all + more);
    Div([
      if isOpen.value then Input().Id("field").OnBlur(say("left field ")).OnChange((text: string) => say("field=" + text + " ")).OnKey("Escape", isOpen.Set(false)) else Text("closed"),
      Ul(Each(rows.value, (row: string) =>
        Li().Key(row).With([Input().Id(row).OnBlur(say("left " + row + " ")).OnChange((text: string) => say(row + "=" + text + " ")).OnKey("Escape", rows.Set(["two", "three", "one"])).OnKey("Delete", rows.Set(["two"]))]))),
      P("log: " + log.value),
      P(use.path), Button("Far").OnClick(Go("/gone/../gone?q=a b\U{e9}'&<|{}>#c d'{")), Button("Near").OnClick(Go("?"))
    ])
  }

  // Each says when it comes into the page.
  function Shown(use: Hooks): Html {
    var open, count := use.State("open", false), use.State("count", 0);
    var more := count.Change((n: int) => n + 1);
    Div([P("Seen " + Str(count.value)).OnShow(more), Button("More").OnClick(open.Change((on: bool) => !on)), if open.value then P("Here I am").OnShow(more) else Nothing])
  }

  // Its timer gets faster.
  function Pace(use: Hooks): Html {
    var n, pause := use.State("n", 0), use.State("pause", 1000 as nat);
    Div([P(if use.Every("x", pause.value, n.Change((n: int) => n + 1)) then "At " + Str(n.value) else ""), Button("Faster").OnClick(pause.Set(100))])
  }

  // Its server is found from the address of the page.
  function Deep(use: Hooks): Html {
    Div([
      match use.Load("names", Fetch("../api/names", S.ListOf(S.Strings())))
      case Ready(all) => P("There are " + Str(|all|))
      case _ => P("Please wait"),
      Link("Up", "./.././counter?x=../y")
    ])
  }

  // What only a browser knows: what can be seen, where the mouse is, and what has the focus.
  function Looks_(use: Hooks): Html {
    Div([
      P("Always here"),
      P("Never here").Id("never").Style(Css.Look([Css.Display("none")])),
      Div([P("Help"), P("It is easy").Id("help").Style(Css.Look([Css.Set("visibility", "hidden")]))]).Id("card").Style(Css.Look([Css.Color("black")])),
      Input().Hint("First"), Input().Id("second").Hint("Second"),
      Button("To the second").OnClick(Focus("second")),
      P("As it is around").Id("around").Style(Around)
    ])
  }

  const Around := Css.Look([
    Css.Color("rgb(1, 2, 3)"), Css.Narrow(600, [Css.Color("rgb(4, 5, 6)")]), Css.Dark([Css.Background("rgb(7, 8, 9)")]),
    Css.Set("border", "1px solid black"), Css.Set("border-top-width", "2px")
  ])

  function Hello(use: Hooks): Html {
    var name := use.Saved("name", S.Strings(), "nobody");
    Div([P("Hello ").With([Strong(name.value), Text("!")]), Input().Bind(name).Hint("Your name")])
  }
}
