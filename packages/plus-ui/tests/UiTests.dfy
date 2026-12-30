module UiTests {
  import opened Std.Wrappers
  import opened Plus.Ui
  import opened Css = Plus.Css
  import opened Plus.UiTest
  import H = Plus.Html
  import S = Plus.Schema
  import opened Plus.UiPage

  // ---------------------------------------------------------------- state

  function Counter(use: Hooks): Html {
    var count := use.State("count", 0);
    Button("Clicked " + Str(count.value) + " times").OnClick(count.Set(count.value + 1))
  }

  function Two(use: Hooks): Html { Div([Counter(use.At("left")).Id("left"), Counter(use.At("right")).Id("right")]) }

  method {:test} Counts()
    decreases *
  {
    var screen := new Screen(Counter);
    screen.Click("Clicked 0 times");
    screen.Click("Clicked 1 times");
    var text := screen.Text();
    expect text == "Clicked 2 times", text;
  }

  method {:test} EachComponentHasItsOwnState()
    decreases *
  {
    var screen := new Screen(Two);
    screen.Click("#right");
    screen.Click("#right");
    screen.Click("#left");
    var text := screen.Text();
    expect text == "Clicked 1 times Clicked 2 times", text;
  }

  // ---------------------------------------------------------------- lists and forms

  datatype Todo = Todo(id: nat, text: string, done: bool)

  function Todos(use: Hooks): Html {
    var todos := use.State("todos", []);
    var draft := use.State("draft", "");
    var add := if draft.value == "" then Skip else todos.Change((all: seq<Todo>) => all + [Todo(|all|, draft.value, false)]).And(draft.Set(""));
    var left := |seq(|todos.value|, i requires 0 <= i < |todos.value| => todos.value[i])|;
    Div([
      Form([Input().Bind(draft).Hint("What to do"), Submit("Add")]).OnSubmit(add),
      Ul(Each(todos.value, (todo: Todo) => Cached(TodoRow, (todo, todos.slot)))),
      P(Str(left) + " in all")
    ])
  }

  function TodoRow(it: (Todo, Slot<seq<Todo>>)): Item {
    var (todo, todos) := it;
    Li().Key(Str(todo.id)).With([
      Label(todo.text).With([Checkbox(todo.done).OnTick((on: bool) => todos.Change((all: seq<Todo>) => Ticked(all, todo.id, on)))]),
      Button("Remove " + todo.text).OnClick(todos.Change((all: seq<Todo>) => seq(|all|, i requires 0 <= i < |all| => all[i])))
    ]).Class(if todo.done then "done" else "open")
  }

  function Ticked(all: seq<Todo>, id: nat, on: bool): seq<Todo> {
    seq(|all|, i requires 0 <= i < |all| => if all[i].id == id then all[i].(done := on) else all[i])
  }

  method {:test} FillsInAForm()
    decreases *
  {
    var screen := new Screen(Todos);
    screen.Click("Add");
    var text := screen.Text();
    expect text == "Add 0 in all", text;
    screen.Type("What to do", "Buy milk");
    var value := screen.ValueOf("What to do");
    expect value == "Buy milk";
    screen.Click("Add");
    screen.Type("What to do", "Sleep");
    screen.Click("Add");
    text := screen.Text();
    expect text == "Add Buy milk Remove Buy milk Sleep Remove Sleep 2 in all", text;
    screen.Tick("Buy milk");
    var html := screen.Html();
    expect html == "<div><form><input value=\"\" placeholder=\"What to do\"><button>Add</button></form><ul><li class=\"done\"><label>Buy milk<input type=\"checkbox\" checked></label><button type=\"button\">Remove Buy milk</button></li><li class=\"open\"><label>Sleep<input type=\"checkbox\"></label><button type=\"button\">Remove Sleep</button></li></ul><p>2 in all</p></div>", html;
  }

  function Keys(use: Hooks): Html {
    var said := use.State("said", "");
    var say := (more: string) => said.Change((s: string) => s + more);
    Input(said.value).Id("field").Class("a").Class("b").Id("keys").OnKey("Enter", say("e")).OnKey("Escape", say("x")).OnKey("Enter", say("!"))
  }

  method {:test} AddsListenersAndClasses()
    decreases *
  {
    var screen := new Screen(Keys);
    screen.Press("#keys", "Enter");
    screen.Press("#keys", "Escape");
    screen.Press("#keys", "a");
    var html := screen.Html();
    expect html == "<input value=\"e!x\" id=\"keys\" class=\"a b\">", html;
  }

  // ---------------------------------------------------------------- servers

  function Names(use: Hooks): Html {
    var names := use.Load("names", Fetch("/names", S.ListOf(S.Strings())));
    Div([
      match names
      case Loading => P("Please wait")
      case Ready(all) => Ul(Each(all, (name: string) => Li(name)))
      case Refused(message) => P("No: " + message),
      Button("Again").OnClick(use.Reload("names"))
    ])
  }

  method {:test} LoadsFromAServer()
    decreases *
  {
    var screen := new Screen(Names);
    var text := screen.Text();
    expect text == "Please wait Again", text;
    screen.Answer("/names", 200, "[\"Ana\",\"Ben\"]");
    text := screen.Text();
    expect text == "Ana Ben Again", text;
    // The old names stay until there are new ones, and an answer that comes too late does not count.
    screen.Click("Again");
    screen.Click("Again");
    text := screen.Text();
    expect text == "Ana Ben Again", text;
    expect |screen.browser.asked| == 2;
    var late := screen.browser.asked[0].0;
    screen.browser.asked := screen.browser.asked[1..];
    screen.Answer("/names", 200, "[\"Cleo\"]");
    screen.page.Answered(late, IsAnswer(Answer(200, "[\"Late\"]")));
    screen.Go();
    text := screen.Text();
    expect text == "Cleo Again", text;
    screen.Click("Again");
    screen.Answer("/names", 503, "{\"detail\":\"we are closed\"}");
    text := screen.Text();
    expect text == "No: we are closed Again", text;
    screen.Click("Again");
    screen.Answer("/names", 0);
    text := screen.Text();
    expect text == "No: no connection Again", text;
    screen.Click("Again");
    screen.Answer("/names", 200, "[1]");
    text := screen.Text();
    expect text == "No: the answer is not what was expected: [0] must be a string Again", text;
  }

  // ---------------------------------------------------------------- time, paths, what is saved

  function Clock(use: Hooks): Html {
    var seconds := use.State("seconds", 0);
    var isOn := use.State("on", true);
    Div([P(Str(seconds.value)), Button("Stop").OnClick(isOn.Set(false))])
      .Class(if isOn.value && use.Every("tick", 1000, seconds.Change((n: int) => n + 1)) then "on" else "off")
  }

  // What is not shown yet can get a value, and what is no longer shown forgets its own.
  function Opens(use: Hooks): Html {
    var open := use.State("open", false);
    Div([
      Button("open").OnClick(open.Set(true).Then((_: ()) => use.At("in").State("draft", "empty").Set("preset"))),
      Button("close").OnClick(open.Set(false)), Button("again").OnClick(open.Set(true)),
      if open.value then P(use.At("in").State("draft", "empty").value) else Nothing
    ])
  }

  method {:test} SetsWhatIsNotShownYet()
    decreases *
  {
    var screen := new Screen(Opens);
    screen.Click("open");
    var text := screen.Text();
    expect text == "open close again preset", text;
    screen.Click("close");
    screen.Click("again");
    text := screen.Text();
    expect text == "open close again empty", text;
  }

  // A timer and an event with the same name, and an event that two listen to.
  function Beats(use: Hooks): Html {
    var a, b, c := use.State("a", 0), use.State("b", 0), use.State("c", 0);
    var asks := use.Every("x", 100, a.Change((n: int) => n + 1)) && use.On("x", (_: Event) => b.Change((n: int) => n + 1)) && use.On("x", (_: Event) => c.Change((n: int) => n + 2));
    P(if asks then Str(a.value) + " " + Str(b.value) + " " + Str(c.value) else "")
  }

  method {:test} HearsAll()
    decreases *
  {
    var screen := new Screen(Beats);
    screen.Pass(350);
    screen.Hear("x");
    var text := screen.Text();
    expect text == "3 1 2", text;
  }

  method {:test} FollowsPaths() {
    expect Resolved("/a", "/b/c") == "/a" && Resolved("a", "/b/c?x=/#y") == "/b/a" && Resolved("?q=1", "/b/c?x#y") == "/b/c?q=1";
    expect Resolved("#z", "/b/c?x#y") == "/b/c?x#z" && Resolved("", "/b?c") == "/b?c";
  }

  // What Pack promises is for data, and an int is that.
  lemma CountsWhatItSays(use: Hooks, last: Option<Any>)
    ensures var question := use.State("count", 0).Set(3).state.question;
            use.(store := use.store[question.slot := question.step(last)]).State("count", 0).value == 3
  {
    S.SimpleSchemasAreCorrect();
    SchemaIsData(S.Ints());
    SetIsSeen(use, "count", 0, 3, last);
  }

  method {:test} Repeats()
    decreases *
  {
    var screen := new Screen(Clock);
    screen.Pass(3500);
    var text := screen.Text();
    expect text == "3 Stop", text;
    screen.Pass(500);
    screen.Click("Stop");
    screen.Pass(5000);
    text := screen.Text();
    expect text == "4 Stop", text;
  }

  function Site(use: Hooks): Html {
    var name := use.Saved("name", S.Strings(), "nobody");
    Div([Link("Home", "/"), Link("About", "/about"), if use.path == "/about" then P("About us") else P("Hello " + name.value), Input().Bind(name).Id("name")])
  }

  method {:test} HasPagesAndRemembers()
    decreases *
  {
    var screen := new Screen(Site);
    screen.Click("About");
    var text := screen.Text();
    expect text == "Home About About us", text;
    screen.Back("/");
    screen.Type("#name", "Ana");
    var again := new Screen(Site, saved := screen.browser.saved);
    text := again.Text();
    expect text == "Home About Hello Ana", text;
  }

  // ---------------------------------------------------------------- what goes wrong

  method {:test} SaysWhatNobodyHandled()
    decreases *
  {
    var screen := new Screen((use: Hooks) => Button("Go").OnClick(Delete("/x")));
    screen.Click("Go");
    screen.Answer("/x", 404);
    expect screen.browser.problems == ["the server answered 404"];
    var handled := new Screen(Handled);
    handled.Click("Go");
    handled.Answer("/x", 404);
    expect handled.browser.problems == [];
    var text := handled.Text();
    expect text == "Go the server answered 404", text;
  }

  function Handled(use: Hooks): Html {
    var problem := use.State("problem", "");
    Div([Button("Go").OnClick(Delete("/x").Else((message: string) => problem.Set(message))), P(problem.value)])
  }

  // ---------------------------------------------------------------- what is written

  const Card := Look([Padding("1rem"), Hover([Color("red")]), Narrow(600, [Padding("0"), Hover([Color("blue")])])])

  method {:test} WritesSafely() {
    var html := H.Render(Div([A("<b>").Href("javascript:alert(1)").Title("\"x\" & 'y'"), Img("data:text/html,x", ""), Img("data:image/png;base64,AA==", "a"),
                              Link("a", "/b?c&d").Style(Card), P().Style(Card).Style(Look([Color("}</style>"), Color("green")])), Hr()]).node);
    expect html == "<style>[data-look=\"0\"]{padding:1rem;}[data-look=\"0\"]:hover{color:red;}@media (max-width: 600px){[data-look=\"0\"]{padding:0;}[data-look=\"0\"]:hover{color:blue;}}"
                 + "[data-look=\"1\"]{padding:1rem;}[data-look=\"1\"]:hover{color:red;}@media (max-width: 600px){[data-look=\"1\"]{padding:0;}[data-look=\"1\"]:hover{color:blue;}}[data-look=\"1\"]{color:green;}</style>"
                 + "<div><a href=\"\" title=\"&quot;x&quot; &amp; 'y'\">&lt;b&gt;</a><img src=\"\" alt=\"\"><img src=\"data:image/png;base64,AA==\" alt=\"a\">"
                 + "<a href=\"/b?c&amp;d\" data-look=\"0\">a</a><p data-look=\"1\"></p><hr></div>", html;
  }

  method {:test} KnowsUrls() {
    var fine := ["", "/a", "a/b:c", "https://a.com", "#javascript:x", "?a:b", "mailto:a@b.c", "app://localhost/x", "data:image/png;base64,AA"];
    for i := 0 to |fine| { expect H.IsSafeUrl(fine[i]), fine[i]; }
    var not := ["javascript:x", "JavaScript:x", " javascript:x", "java\nscript:x", "\tjavascript:x", "vbscript:x", "data:text/html,x", "\U{1}javascript:x", "x:", "data:image/svg+xml,<svg/>", "data:image/png+xml,x", "data:image/PNG;x"];
    for i := 0 to |not| { expect !H.IsSafeUrl(not[i]), not[i]; }
    expect H.AddressFor("img", "data:image/svg+xml,<svg/>") != "" && H.AddressFor("iframe", "data:image/svg+xml,<svg/>") == "";
  }

  // Names written in a program are proved to be fine without help.
  function Player(): Html { Other("video").Attr("controls", "").Attr("data-a-long-name", "x") }
  function Drawing(): Html { Svg("0 0 1 1", [Draw("linearGradient", [Draw("stop").Attr("stop-color", "red").Attr("offset", "1")]), Draw("polyline").Attr("points", "1,2")]) }
  function Asking(): Html { Div([Other("dialog", [Other("progress").Attr("max", "3").Attr("aria-valuenow", "2")])]) }

  method {:test} KnowsNames() {
    var fine := ["div", "viewBox", "foreignObject", "aria-label", "data-id", "h1", "option"];
    for i := 0 to |fine| { expect H.IsName(fine[i]), fine[i]; }
    var not := ["", "script", "SCRIPT", "Style", "srcDoc", "Base", "onclick", "OnClick", "data-look", "animate", "Set", "a b", "a>", "xlink:href", "1a", "-a", "\U{e9}"];
    for i := 0 to |not| { expect !H.IsName(not[i]), not[i]; }
    // Those that a program puts there without the functions for it are left out as well.
    var html := H.Render(Div([Element(H.Tag("SCRIPT", "", [], [], [H.Text("x")])), Other("iframe").Attr("SRC", "javascript:x"),
                              A("a").Put(H.Attribute("HREF", "javascript:x")).Put(H.Attribute("onClick", "x")).Put(H.Property("innerHTML", "x"))]).node);
    expect html == "<div><iframe SRC=\"\"></iframe><a HREF=\"\">a</a></div>", html;
  }

  method {:test} KnowsValuesOfCss() {
    var fine := ["red", "rgb(1 2 3 / 0.5)", "url(a.png)", "url( \"a(b\" )", "\"it's\"", "repeat(2, [a] minmax(0, 1fr))", "calc((1px + 2px) * 3)", "URL('x')", "url()"];
    for i := 0 to |fine| { expect Css.IsValue(fine[i]), fine[i]; }
    var not := ["", "(]", "[)", "([)]", "(", ")", "url(x')')", "URL(x\"\")", "url(a(b))", "url( a'b)", "'", "a;b", "a}b", "a/*b", "a\\b", "url(x"];
    for i := 0 to |not| { expect !Css.IsValue(not[i]), not[i]; }
  }

  // Proofs that a program can have about its own pages.
  lemma CounterSaysHowMany(use: Hooks)
    ensures Counter(use).node.children == [H.Text("Clicked " + Str(use.State("count", 0).value) + " times")]
  {
  }
}
