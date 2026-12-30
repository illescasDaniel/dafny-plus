// The pages that the tests try.
module PageViews {
  import opened Std.Wrappers
  import opened Plus.Ui
  import S = Plus.Schema
  import Css = Plus.Css

  function All(use: Hooks): Html {
    match use.path
    case "/counter" => Counter(use)
    case "/todos" => Todos(use)
    case "/size" => Size(use)
    case "/keys" => Keys(use)
    case "/names" => Names(use)
    case "/program" => Program(use)
    case "/clock" => Clock(use)
    case "/hello" => Hello(use)
    case "/looks" => Looks_(use)
    case _ => Div([H1("Pages"), Link("Counter", "/counter"), Link("Clock", "/clock")])
  }

  function Counter(use: Hooks): Html {
    var count := use.State("count", 0);
    Button("Clicked " + Str(count.value) + " times").OnClick(count.Set(count.value + 1))
  }

  datatype Todo = Todo(id: nat, text: string, done: bool)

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

  function Ticked(all: seq<Todo>, id: nat, on: bool): seq<Todo> { if all == [] then [] else [if all[0].id == id then all[0].(done := on) else all[0]] + Ticked(all[1..], id, on) }
  function Without(all: seq<Todo>, id: nat): seq<Todo> { if all == [] then [] else (if all[0].id == id then [] else [all[0]]) + Without(all[1..], id) }
  function Left(all: seq<Todo>): nat { if all == [] then 0 else (if all[0].done then 0 else 1) + Left(all[1..]) }

  function Size(use: Hooks): Html {
    var size := use.State("size", "m");
    Div([Select(size.value, [Choice("Small", "s"), Choice("Middle", "m"), Choice("Large", "l")]).Says("Size").OnChange((one: string) => size.Set(one)), P("It is " + size.value)])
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
      Button("Again").OnClick(use.Reload("names")),
      Button("Send").OnClick(Post("/api/names", PersonSchema(), Person("Cleo", 3), S.Strings()).As(()))
    ])
  }

  function Program(use: Hooks): Html {
    var result := use.State("result", 0);
    Div([Button("Double").OnClick(Call("double", S.Ints(), 21, S.Ints()).Then((n: int) => result.Set(n))), P(Str(result.value))])
  }

  function Clock(use: Hooks): Html {
    var seconds := use.State("seconds", 0);
    var isOn := use.State("on", true);
    var network := use.State("network", "");
    var hears := use.On("offline", (_: Event) => network.Set("There is no network"));
    Div([P(Str(seconds.value)), Button("Stop").OnClick(isOn.Set(false)), if hears then P(network.value) else Nothing])
      .Class(if isOn.value && use.Every("tick", 1000, seconds.Change((n: int) => n + 1)) then "on" else "off")
  }

  // What only a browser knows: what can be seen, where the mouse is, and what has the focus.
  function Looks_(use: Hooks): Html {
    Div([
      P("Always here"),
      P("Never here").Id("never").Style(Css.Look([Css.Display("none")])),
      Div([P("Help"), P("It is easy").Id("help").Style(Css.Look([Css.Set("visibility", "hidden")]))]).Id("card").Style(Css.Look([Css.Color("black")])),
      Input().Hint("First"), Input().Id("second").Hint("Second"),
      Button("To the second").OnClick(Focus("second"))
    ])
  }

  function Hello(use: Hooks): Html {
    var name := use.Saved("name", S.Strings(), "nobody");
    Div([P("Hello ").With([Strong(name.value), Text("!")]), Input().Bind(name).Hint("Your name")])
  }
}
