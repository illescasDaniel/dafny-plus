// What is written, and what can be proved about a page. Pages that somebody uses are in the tests of plus-ui-test.
module UiTests {
  import opened Std.Wrappers
  import opened Plus.Ui
  import opened Css = Plus.Css
  import H = Plus.Html
  import S = Plus.Schema
  import opened Plus.UiPage

  // ---------------------------------------------------------------- state and addresses

  function Counter(use: Hooks): Html {
    var count := use.State("count", 0);
    Button("Clicked " + Str(count.value) + " times").OnClick(count.Set(count.value + 1))
  }

  method {:test} FollowsPaths() {
    expect Resolved("/a", "/b/c") == "/a" && Resolved("a", "/b/c?x=/#y") == "/b/a" && Resolved("?q=1", "/b/c?x#y") == "/b/c?q=1";
    expect Resolved("#z", "/b/c?x#y") == "/b/c?x#z" && Resolved("", "/b?c") == "/b?c";
    expect Resolved("../a?b=/../c", "/x/y/z") == "/x/a?b=/../c" && Resolved("./a/", "/x/y") == "/x/a/" && Resolved("..", "/x/y/z") == "/x/";
    expect Resolved("/../../a/./.b/..c", "/") == "/a/.b/..c" && Resolved(".", "/x/y") == "/x/" && Resolved("/a/..", "/") == "/";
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
    var fine := ["", "/a", "a/b:c", "https://a.com", "#javascript:x", "?a:b", "HTTPS://A.com", "MailTo:a@b.c", "mailto:a@b.c", "app://localhost/x", "data:image/png;base64,AA"];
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
