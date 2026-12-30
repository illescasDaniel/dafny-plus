// The page of js-framework-benchmark with Plus.Ui: a table whose rows are made, changed, swapped and removed.
module Rows {
  import opened Plus.Ui
  import opened Plus.Buffers
  import Plus.Text

  const Adjectives := ["pretty", "large", "big", "small", "tall", "short", "long", "handsome", "plain", "quaint", "clean", "elegant", "easy", "angry",
    "crazy", "helpful", "mushy", "odd", "unsightly", "adorable", "important", "inexpensive", "cheap", "expensive", "fancy"]
  const Colours := ["red", "yellow", "blue", "green", "pink", "brown", "purple", "brown", "white", "black", "orange"]
  const Nouns := ["table", "chair", "house", "bbq", "desk", "car", "pony", "cookie", "sandwich", "burger", "pizza", "mouse", "keyboard"]

  datatype Line = Line(id: nat, text: string)

  datatype Data = Data(lines: seq<Line> := [], selected: nat := 0, made: nat := 0, seed: Seed := 1)
  {
    function Run(count: nat): Data { Data(made := made, seed := seed).Add(count) }

    function Add(count: nat): Data { Data(lines + Made(made, seed, count), selected, made + count, After(seed, 3 * count)) }

    function Update(): Data {
      this.(lines := seq(|lines|, i requires 0 <= i < |lines| => if i % 10 == 0 then lines[i].(text := lines[i].text + " !!!") else lines[i]))
    }

    function Swap(): Data { if |lines| < 999 then this else this.(lines := lines[1 := lines[998]][998 := lines[1]]) }

    function Remove(line: Line): Data { var i := Find(lines, line.id, 0); if i == |lines| then this else this.(lines := lines[..i] + lines[i + 1..]) }
  }

  function Find(lines: seq<Line>, id: nat, i: nat): (r: nat)
    requires i <= |lines|
    ensures i <= r <= |lines|
    decreases |lines| - i
  {
    if i == |lines| || lines[i].id == id then i else Find(lines, id, i + 1)
  }

  // ---- the words: MINSTD, the same for every page of this benchmark

  // Numbers up to 2^52, for which the browser needs no larger ones.
  newtype Seed = x: int | 0 <= x < 0x10_0000_0000_0000 witness 1

  function Next(seed: Seed): Seed { ((seed % 2147483647) * 16807) % 2147483647 }
  function {:tailrecursion} After(seed: Seed, steps: nat): Seed decreases steps { if steps == 0 then seed else After(Next(seed), steps - 1) }

  function Pick(words: seq<string>, seed: Seed): string
    requires 0 < |words| < 100
  {
    words[seed % |words| as Seed]
  }

  function LineOf(id: nat, seed: Seed): Line {
    var a, b, c := Next(seed), Next(Next(seed)), Next(Next(Next(seed)));
    Line(id, Pick(Adjectives, a) + " " + Pick(Colours, b) + " " + Pick(Nouns, c))
  }

  function Made(before: nat, seed: Seed, count: nat): seq<Line>
    decreases count
  {
    if count == 0 then [] else [LineOf(before + 1, seed)] + Made(before + 1, After(seed, 3), count - 1)
  } by method {
    var lines := new Buffer<Line>();
    var at := seed;
    for i := 0 to count
      invariant lines.Valid() && fresh(lines.Own())
      invariant Made(before, seed, count) == lines.all + Made(before + i, at, count - i)
    {
      lines.Put(LineOf(before + i + 1, at));
      at := After(at, 3);
    }
    var all := lines.Contents();
    return all;
  }

  // ---- the page

  const Thousand := Data().Run(1000)

  function App(use: Hooks): Html {
    var data := use.State("data", if Text.EndsWith(use.path, "?rows=1000") then Thousand else Data());
    Div([
      Div([
        Div([
          Div([H1("Rows")]).Class("col-md-6"),
          Div([
            Div([
              Work("run", "Create 1,000 rows", data.Change((d: Data) => d.Run(1000))),
              Work("runlots", "Create 10,000 rows", data.Change((d: Data) => d.Run(10000))),
              Work("add", "Append 1,000 rows", data.Change((d: Data) => d.Add(1000))),
              Work("update", "Update every 10th row", data.Change((d: Data) => d.Update())),
              Work("clear", "Clear", data.Change((d: Data) => d.(lines := [], selected := 0))),
              Work("swaprows", "Swap Rows", data.Change((d: Data) => d.Swap()))
            ]).Class("row")
          ]).Class("col-md-6")
        ]).Class("row")
      ]).Class("jumbotron"),
      Table([Tbody(Each(data.value.lines, (line: Line) => Cached(LineRow, (line, line.id == data.value.selected, data.slot))))])
        .Class("table table-hover table-striped test-data"),
      Icon("preloadicon glyphicon glyphicon-remove")
    ]).Class("container")
  }

  function Work(id: string, title: string, task: Do): Html {
    Div([Button(title).Class("btn btn-primary btn-block").Id(id).OnClick(task)]).Class("col-sm-6 smallpad")
  }

  function LineRow(it: (Line, bool, Slot<Data>)): Row {
    var (line, isSelected, data) := it;
    Tr([
      Td(Str(line.id)).Class("col-md-1"),
      Td().With([A(line.text).OnClick(data.Change((d: Data) => d.(selected := line.id)))]).Class("col-md-4"),
      Td().With([A().With([Icon("glyphicon glyphicon-remove")]).OnClick(data.Change((d: Data) => d.Remove(line)))]).Class("col-md-1"),
      Td().Class("col-md-6")
    ]).Key(Str(line.id)).Class(if isSelected then "danger" else "")
  }

  function Icon(name: string): Html { Span().Class(name).Attr("aria-hidden", "true") }
}
