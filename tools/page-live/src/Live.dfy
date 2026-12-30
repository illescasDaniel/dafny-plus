module PageLive {
  import opened Plus.Ui
  import opened Std.Wrappers
  import H = Plus.Html
  import Css = Plus.Css
  import S = Plus.Schema
  import LiveTrees
  import LiveValues   // for LiveExterns.js

  const Steps := 400
  const Values := 20000

  // Each value in a look, and after it one that has to count whatever the value was.
  function Looks(): seq<Html> {
    seq(Values, i requires 0 <= i =>
      var value := LiveTrees.ValueOf(i);
      if Css.IsValue(value) then Div([Div().Style(Css.Look([Css.Set("color", value)])), Em(value).Style(Css.Look([Css.Set("order", Str(i + 1))])).Attr("data-order", Str(i + 1))]) else Nothing)
  }

  function App(use: Hooks): Html {
    var step := use.State("step", 0);
    var problems := use.State("problems", []);
    var values := use.Load("values", Call("values", S.Bools(), true, S.Strings()));
    var looks := use.Load("looks", Call("looks", S.Bools(), true, S.Strings()));
    var trees := use.Load("trees", Walk(step, problems, 0));
    Div([
      Div([Element(LiveTrees.Tree(step.value, 0, 4)), Text(""), Div([Text(if step.value % 2 == 0 then "" else "odd")])]).Id("tree"),
      Pre(match values case Ready(text) => text case Refused(message) => "FAILED " + message case Loading => "").Id("values"),
      Div(Looks()).Id("looks"),
      Pre(match looks case Ready(text) => text case Refused(message) => "FAILED " + message case Loading => "").Id("css"),
      Ul(Each(problems.value, (problem: string) => Li(problem))).Id("problems"),
      P(if trees.Refused? then "FAILED " + trees.message else if values.Loading? || looks.Loading? || trees.Loading? then "working" else if problems.value == [] then "all fine" else "FAILED").Id("end")
    ])
  }

  // How much of them is the same.
  function {:tailrecursion} Same(a: string, b: string, i: nat): nat decreases |a| - i { if i < |a| && i < |b| && a[i] == b[i] then Same(a, b, i + 1) else i }

  function Part(text: string, at: nat): string { if at + 60 <= |text| then text[at..at + 60] else if at <= |text| then text[at..] else "" }

  // Goes from one tree to the next, and compares what is in the page each time.
  function Walk(step: State<nat>, problems: State<seq<string>>, i: nat): Task<bool>
    decreases Steps - i
  {
    if i >= Steps then Done(true)
    else
      step.Set(i).Then((_: ()) => Wait(0)).Then((_: ()) => Call("look", S.Bools(), true, S.Strings())).Then((there: string) =>
        var expected := LiveTrees.Said(LiveTrees.Tree(i, 0, 4)) + "''" + "div{}[" + (if i % 2 == 0 then "''" else "'odd'") + "]";
        if there == expected then Done(())
        else problems.Change((all: seq<string>) => if |all| > 3 then all else all + ["after step " + Str(i) + ", from character " + Str(Same(there, expected, 0)) + ": " + Part(there, Same(there, expected, 0)) + " and not " + Part(expected, Same(there, expected, 0))]))
      .Then((_: ()) => Walk(step, problems, i + 1))
  }
}
