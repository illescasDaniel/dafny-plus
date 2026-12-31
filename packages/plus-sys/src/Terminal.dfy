// Plus.Terminal: colours, tables, progress and questions for programs that people use in a terminal.
//
//   Terminal.PrintLine([T("error").Red().Bold(), T(": no such file "), T(name).Underlined()]);
//   Terminal.Print(Terminal.Table([Column("File"), Column("Size", Right)], rows));
//   var name :- Terminal.Ask("Your name?");
//
// There are colours when a person reads it, and none in a file or a pipe, or when NO_COLOR is set. Text from outside cannot bring
// codes of its own: Render replaces them (lemma ShowsWhatWasSaid).
module Plus.Terminal {
  import opened Std.Wrappers
  import Clock
  import Console
  import Env
  import Format
  import Parse
  import Text

  datatype Color = Black | Red | Green | Yellow | Blue | Magenta | Cyan | White | Bright(color: Color) | Rgb(red: bv8, green: bv8, blue: bv8)

  datatype Style = Style(color: Option<Color> := None, background: Option<Color> := None, bold: bool := false, dim: bool := false, italic: bool := false, underlined: bool := false)

  // Some text in one style. T("saved").Green().Bold()
  datatype Piece = Piece(text: string, style: Style := Style()) {
    function In(color: Color): Piece { this.(style := style.(color := Some(color))) }
    function On(color: Color): Piece { this.(style := style.(background := Some(color))) }
    function Red(): Piece { In(Color.Red) }
    function Green(): Piece { In(Color.Green) }
    function Yellow(): Piece { In(Color.Yellow) }
    function Blue(): Piece { In(Color.Blue) }
    function Magenta(): Piece { In(Color.Magenta) }
    function Cyan(): Piece { In(Color.Cyan) }
    function Gray(): Piece { In(Bright(Color.Black)) }
    function Bold(): Piece { this.(style := style.(bold := true)) }
    function Dim(): Piece { this.(style := style.(dim := true)) }
    function Italic(): Piece { this.(style := style.(italic := true)) }
    function Underlined(): Piece { this.(style := style.(underlined := true)) }
  }

  function T(text: string): Piece { Piece(text) }

  // ---------------------------------------------------------------- as text

  // What a terminal is to show: lines and tabs stay, and of other control characters there is only a ?. Lines can end as on Windows.
  function Clean(text: string): (r: string)
    ensures forall c <- r :: IsShown(c)
  { var all := Text.Replace(text, "\r\n", "\n"); seq(|all|, i requires 0 <= i < |all| => if IsShown(all[i]) then all[i] else '?') }

  predicate IsShown(c: char) { c == '\n' || c == '\t' || !Text.IsControl(c) }

  const Escape: char := '\U{1b}'

  function Render(pieces: seq<Piece>, colors: bool): string
    decreases |pieces|
  { if pieces == [] then "" else RenderPiece(pieces[0], colors) + Render(pieces[1..], colors) }

  function RenderPiece(piece: Piece, colors: bool): string {
    var codes := CodesOf(piece.style);
    if colors && codes != [] && piece.text != "" then Code(codes) + Clean(piece.text) + Code([0]) else Clean(piece.text)
  }

  function Code(numbers: seq<nat>): string { [Escape, '['] + Numbers(numbers) + "m" }

  function Numbers(numbers: seq<nat>): (r: string)
    ensures forall c <- r :: c != 'm'
    decreases |numbers|
  {
    if numbers == [] then ""
    else
      var first := Format.Nat(numbers[0]);
      assert forall c <- first :: c != 'm' by { forall c <- first ensures c != 'm' { assert Parse.IsDigit(c); } }
      if |numbers| == 1 then first else first + ";" + Numbers(numbers[1..])
  }

  function CodesOf(style: Style): seq<nat> {
    (if style.bold then [1] else []) + (if style.dim then [2] else []) + (if style.italic then [3] else []) + (if style.underlined then [4] else [])
    + (match style.color case Some(c) => ColorCodes(c, 30) case None => []) + (match style.background case Some(c) => ColorCodes(c, 40) case None => [])
  }

  // `base` is 30 for text and 40 for what is behind it.
  function ColorCodes(color: Color, base: nat): seq<nat> {
    match color
    case Rgb(r, g, b) => [base + 8, 2, r as nat, g as nat, b as nat]
    case Bright(Rgb(r, g, b)) => [base + 8, 2, r as nat, g as nat, b as nat]
    case Bright(c) => [base + 60 + Place(c)]
    case c => [base + Place(c)]
  }

  function Place(color: Color): nat {
    match color
    case Black => 0 case Red => 1 case Green => 2 case Yellow => 3 case Blue => 4 case Magenta => 5 case Cyan => 6 case _ => 7
  }

  // ---------------------------------------------------------------- how wide it is

  // Columns that a character takes: 2 for Chinese, Japanese, Korean and most emoji, 0 for accents that go on the one before.
  // A flag is two characters, of 1 each.
  function Columns(c: char): nat {
    // Often: usual letters, dashes and dots, lines of boxes.
    if c < '\U{300}' || '\U{2010}' <= c <= '\U{2027}' || '\U{2500}' <= c <= '\U{257f}' then 1
    else if IsIn(c, Combining) then 0
    else if c < '\U{1100}' then 1
    else if IsIn(c, Wide) then 2 else 1
  }

  predicate IsIn(c: char, ranges: seq<(char, char)>) { exists r <- ranges :: r.0 <= c <= r.1 }

  const Combining: seq<(char, char)> := [
    ('\U{300}', '\U{36f}'), ('\U{483}', '\U{489}'), ('\U{591}', '\U{5bd}'), ('\U{5bf}', '\U{5bf}'), ('\U{5c1}', '\U{5c2}'), ('\U{5c4}', '\U{5c5}'), ('\U{5c7}', '\U{5c7}'), ('\U{610}', '\U{61a}'),
    ('\U{64b}', '\U{65f}'), ('\U{670}', '\U{670}'), ('\U{6d6}', '\U{6dc}'), ('\U{6df}', '\U{6e4}'), ('\U{6e7}', '\U{6e8}'), ('\U{6ea}', '\U{6ed}'), ('\U{711}', '\U{711}'), ('\U{730}', '\U{74a}'),
    ('\U{7eb}', '\U{7f3}'), ('\U{93a}', '\U{93a}'), ('\U{93c}', '\U{93c}'), ('\U{941}', '\U{948}'), ('\U{94d}', '\U{94d}'), ('\U{951}', '\U{957}'), ('\U{962}', '\U{963}'), ('\U{e31}', '\U{e31}'),
    ('\U{e34}', '\U{e3a}'), ('\U{e47}', '\U{e4e}'), ('\U{1ab0}', '\U{1aff}'), ('\U{1dc0}', '\U{1dff}'), ('\U{200b}', '\U{200f}'), ('\U{2060}', '\U{2060}'), ('\U{20d0}', '\U{20ff}'), ('\U{302a}', '\U{302d}'),
    ('\U{3099}', '\U{309a}'), ('\U{fe00}', '\U{fe0f}'), ('\U{fe20}', '\U{fe2f}'), ('\U{1f3fb}', '\U{1f3ff}'), ('\U{e0100}', '\U{e01ef}')]

  // Those that Unicode calls wide, as of 15.1.
  const Wide: seq<(char, char)> := [
    ('\U{1100}', '\U{115f}'), ('\U{231a}', '\U{231b}'), ('\U{2329}', '\U{232a}'), ('\U{23e9}', '\U{23ec}'), ('\U{23f0}', '\U{23f0}'), ('\U{23f3}', '\U{23f3}'), ('\U{25fd}', '\U{25fe}'), ('\U{2614}', '\U{2615}'),
    ('\U{2648}', '\U{2653}'), ('\U{267f}', '\U{267f}'), ('\U{2693}', '\U{2693}'), ('\U{26a1}', '\U{26a1}'), ('\U{26aa}', '\U{26ab}'), ('\U{26bd}', '\U{26be}'), ('\U{26c4}', '\U{26c5}'), ('\U{26ce}', '\U{26ce}'),
    ('\U{26d4}', '\U{26d4}'), ('\U{26ea}', '\U{26ea}'), ('\U{26f2}', '\U{26f3}'), ('\U{26f5}', '\U{26f5}'), ('\U{26fa}', '\U{26fa}'), ('\U{26fd}', '\U{26fd}'), ('\U{2705}', '\U{2705}'), ('\U{270a}', '\U{270b}'),
    ('\U{2728}', '\U{2728}'), ('\U{274c}', '\U{274c}'), ('\U{274e}', '\U{274e}'), ('\U{2753}', '\U{2755}'), ('\U{2757}', '\U{2757}'), ('\U{2795}', '\U{2797}'), ('\U{27b0}', '\U{27b0}'), ('\U{27bf}', '\U{27bf}'),
    ('\U{2b1b}', '\U{2b1c}'), ('\U{2b50}', '\U{2b50}'), ('\U{2b55}', '\U{2b55}'), ('\U{2e80}', '\U{303e}'), ('\U{3041}', '\U{4dbf}'), ('\U{4e00}', '\U{a4cf}'), ('\U{a960}', '\U{a97f}'), ('\U{ac00}', '\U{d7a3}'),
    ('\U{f900}', '\U{faff}'), ('\U{fe10}', '\U{fe19}'), ('\U{fe30}', '\U{fe6f}'), ('\U{ff01}', '\U{ff60}'), ('\U{ffe0}', '\U{ffe6}'), ('\U{16fe0}', '\U{18d08}'), ('\U{1aff0}', '\U{1b2fb}'), ('\U{1f004}', '\U{1f004}'),
    ('\U{1f0cf}', '\U{1f0cf}'), ('\U{1f18e}', '\U{1f18e}'), ('\U{1f191}', '\U{1f19a}'), ('\U{1f200}', '\U{1f202}'), ('\U{1f210}', '\U{1f23b}'), ('\U{1f240}', '\U{1f248}'), ('\U{1f250}', '\U{1f251}'), ('\U{1f260}', '\U{1f265}'),
    ('\U{1f300}', '\U{1f320}'), ('\U{1f32d}', '\U{1f335}'), ('\U{1f337}', '\U{1f37c}'), ('\U{1f37e}', '\U{1f393}'), ('\U{1f3a0}', '\U{1f3ca}'), ('\U{1f3cf}', '\U{1f3d3}'), ('\U{1f3e0}', '\U{1f3f0}'), ('\U{1f3f4}', '\U{1f3f4}'),
    ('\U{1f3f8}', '\U{1f43e}'), ('\U{1f440}', '\U{1f440}'), ('\U{1f442}', '\U{1f4fc}'), ('\U{1f4ff}', '\U{1f53d}'), ('\U{1f54b}', '\U{1f54e}'), ('\U{1f550}', '\U{1f567}'), ('\U{1f57a}', '\U{1f57a}'), ('\U{1f595}', '\U{1f596}'),
    ('\U{1f5a4}', '\U{1f5a4}'), ('\U{1f5fb}', '\U{1f64f}'), ('\U{1f680}', '\U{1f6c5}'), ('\U{1f6cc}', '\U{1f6cc}'), ('\U{1f6d0}', '\U{1f6d2}'), ('\U{1f6d5}', '\U{1f6d7}'), ('\U{1f6dc}', '\U{1f6df}'), ('\U{1f6eb}', '\U{1f6ec}'),
    ('\U{1f6f4}', '\U{1f6fc}'), ('\U{1f7e0}', '\U{1f7eb}'), ('\U{1f7f0}', '\U{1f7f0}'), ('\U{1f90c}', '\U{1f93a}'), ('\U{1f93c}', '\U{1f945}'), ('\U{1f947}', '\U{1f9ff}'), ('\U{1fa70}', '\U{1fa7c}'), ('\U{1fa80}', '\U{1fa88}'),
    ('\U{1fa90}', '\U{1fabd}'), ('\U{1fabf}', '\U{1fac5}'), ('\U{1face}', '\U{1fadb}'), ('\U{1fae0}', '\U{1fae8}'), ('\U{1faf0}', '\U{1faf8}'), ('\U{20000}', '\U{3fffd}')]

  function Width(text: string): nat {
    if text == "" then 0 else Width(text[..|text| - 1]) + Columns(text[|text| - 1])
  } by method {
    var n: nat := 0;
    for i := 0 to |text|
      invariant n == Width(text[..i])
    {
      assert text[..i + 1][..i] == text[..i];
      n := n + Columns(text[i]);
    }
    assert text[..|text|] == text;
    return n;
  }

  // The longest beginning that is no wider than this.
  function Cut(text: string, most: nat): (r: string)
    ensures Width(r) <= most
  { Prefix(text, most, 0, 0) }

  function Prefix(text: string, most: nat, i: nat, width: nat): (r: string)
    requires i <= |text| && width == Width(text[..i]) && width <= most
    ensures Width(r) <= most
    decreases |text| - i
  {
    if i == |text| || width + Columns(text[i]) > most then text[..i]
    else
      assert text[..i + 1][..i] == text[..i];
      Prefix(text, most, i + 1, width + Columns(text[i]))
  }

  datatype Align = Left | Right

  // Exactly so wide: with spaces, or cut and with a … for what is missing.
  function Fit(text: string, width: nat, align: Align := Left): (r: string)
    ensures Width(r) == width
  {
    var w := Width(text);
    if w <= width then
      WidthOfPadded(text, width - w);
      if align.Left? then text + Text.Repeat(' ', width - w) else Text.Repeat(' ', width - w) + text
    else if width == 0 then ""
    else
      var kept := Cut(text, width - 1);
      assert Width("…") == 1 by { assert "…"[..0] == "" && Columns('…') == 1; }
      WidthOfBoth(kept, "…");
      WidthOfBoth(kept + "…", Text.Repeat(' ', width - 1 - Width(kept)));
      WidthOfRepeated(' ', width - 1 - Width(kept));
      kept + "…" + Text.Repeat(' ', width - 1 - Width(kept))
  }

  // ---------------------------------------------------------------- tables

  // `most`: a longer text in this column is cut.
  datatype Column = Column(title: string, align: Align := Left, most: Option<nat> := None)

  // A line of titles and one for each row; what is missing in a row stays empty.
  function Table(columns: seq<Column>, rows: seq<seq<Piece>>): seq<Piece> {
    var titles := seq(|columns|, i requires 0 <= i < |columns| => T(columns[i].title).Bold());
    var all := [titles] + rows;
    var widths := seq(|columns|, i requires 0 <= i < |columns| => ColumnWidth(columns[i], all, i));
    Rows(columns, widths, all)
  }

  function Rows(columns: seq<Column>, widths: seq<nat>, rows: seq<seq<Piece>>): seq<Piece>
    requires |widths| == |columns|
    decreases |rows|
  { if rows == [] then [] else Row(columns, widths, rows[0], 0) + [T("\n")] + Rows(columns, widths, rows[1..]) }

  function Row(columns: seq<Column>, widths: seq<nat>, row: seq<Piece>, i: nat): seq<Piece>
    requires |widths| == |columns|
    decreases |columns| - i
  {
    if i >= |columns| then []
    else
      var cell := if i < |row| then row[i].(text := OneLine(row[i].text)) else T("");
      // No spaces at the end of a line.
      var fitted := if i + 1 == |columns| && columns[i].align.Left? && Width(cell.text) <= widths[i] then cell.text else Fit(cell.text, widths[i], columns[i].align);
      [cell.(text := fitted)] + (if i + 1 < |columns| then [T("  ")] else []) + Row(columns, widths, row, i + 1)
  }

  function OneLine(text: string): string { Text.Printable(text) }

  function ColumnWidth(column: Column, rows: seq<seq<Piece>>, i: nat): nat {
    var widest := Widest(rows, i, |rows|);
    match column.most case Some(most) => if widest <= most then widest else most case None => widest
  }

  function Widest(rows: seq<seq<Piece>>, i: nat, k: nat): nat
    requires k <= |rows|
  {
    if k == 0 then 0
    else
      var before := Widest(rows, i, k - 1);
      var this_ := if i < |rows[k - 1]| then Width(OneLine(rows[k - 1][i].text)) else 0;
      if this_ > before then this_ else before
  } by method {
    var most: nat := 0;
    for j := 0 to k
      invariant most == Widest(rows, i, j)
    { if i < |rows[j]| { var w := Width(OneLine(rows[j][i].text)); if w > most { most := w; } } }
    return most;
  }

  // ---------------------------------------------------------------- progress

  // ━━━━━━━━───  62%
  function Bar(done: nat, total: nat, width: nat := 30): (pieces: seq<Piece>)
    ensures |pieces| == 3 && Width(pieces[0].text) + Width(pieces[1].text) == width && Width(pieces[2].text) == 5
  {
    var part, percent := Share(done, total, width), Share(done, total, 100);
    BarFits(part, width, percent);
    [T(Text.Repeat('━', part)).Green(), T(Text.Repeat('─', width - part)).Dim(), T(" " + Fit(Format.Nat(percent) + "%", 4, Right))]
  }

  // So much of `whole` as `done` is of `total`.
  function Share(done: nat, total: nat, whole: nat): (r: nat)
    ensures r <= whole
  {
    if total == 0 || done >= total then whole
    else
      Less(whole, done, total);
      whole * done / total
  }

  lemma BarFits(part: nat, width: nat, percent: nat)
    requires part <= width
    ensures Width(Text.Repeat('━', part)) + Width(Text.Repeat('─', width - part)) == width
    ensures Width(" " + Fit(Format.Nat(percent) + "%", 4, Right)) == 5
  {
    WidthOfRepeated('━', part);
    WidthOfRepeated('─', width - part);
    hide Fit;
    WidthOfBoth(" ", Fit(Format.Nat(percent) + "%", 4, Right));
    assert Width(" ") == 1 by { assert " "[..0] == ""; }
  }

  // "Copying ━━━━━━━━━───  62% 5/8", in fewer columns than the window has: a line that breaks cannot be drawn over. The text is cut, then the bar.
  function ProgressLine(what: string, done: nat, total: nat, window: nat): (pieces: seq<Piece>)
    ensures |pieces| == 6 && window > 0 ==> Width(pieces[0].text) + Width(pieces[1].text) + Width(pieces[2].text) + Width(pieces[3].text) + Width(pieces[4].text) + Width(pieces[5].text) < window
  {
    var count := " " + Format.Nat(done) + "/" + Format.Nat(total);
    var fixed_ := Width(count) + 6;
    if window <= fixed_ then
      [T(Cut(count, if window > 0 then window - 1 else 0)), T(""), T(""), T(""), T(""), T("")]
    else
      var free := window - 1 - fixed_;
      var name := Cut(Text.Printable(what), if free > 10 then free - 10 else 0);
      var rest := free - Width(name);
      assert Width(" ") == 1 by { assert " "[..0] == ""; }
      [T(name), T(" ")] + Bar(done, total, if rest > 30 then 30 else rest) + [T(count)]
  }

  // A line on standard error that changes while the program works. Without a terminal it stays silent.
  //
  //   var progress := new Progress("Copying", |files|);
  //   for i := 0 to |files| { ...; progress.Step(); }
  //   progress.End();
  class Progress {
    const what: string
    const total: nat
    var done: nat
    var shown: int           // nanoseconds, when it was last drawn
    var isShown: bool
    const isTerminal: bool
    const colors: bool

    constructor (what: string, total: nat)
      ensures done == 0 && fresh(this)
    {
      var terminal := IsTerminal(StandardError);
      var colors := HasColors(StandardError);
      this.what, this.total, this.done, this.shown, this.isShown, this.isTerminal, this.colors := what, total, 0, 0, false, terminal, colors;
    }

    method Step(n: nat := 1)
      modifies this
      ensures done == old(done) + n
    {
      done := done + n;
      if isTerminal {
        var now := Clock.Monotonic();
        // Drawing takes longer than many a step: ten times in a second is enough.
        if !isShown || now.nanoseconds - shown >= 100_000_000 { shown := now.nanoseconds; Draw(); }
      }
    }

    method Draw()
      modifies this`isShown
    {
      isShown := true;
      var width := WindowWidth();
      var _ := Console.WriteError("\r" + Render(ProgressLine(what, done, total, width), colors) + [Escape] + "[K");
    }

    // Leaves the line as it is at the end.
    method End()
      modifies this`isShown
    { if isTerminal { Draw(); var _ := Console.WriteErrorLine(""); } }
  }

  // ---------------------------------------------------------------- the terminal

  datatype Stream = StandardInput | StandardOutput | StandardError

  method {:extern "Plus.TerminalExterns", "IsTerminal"} IsTerminal(stream: Stream) returns (r: bool)

  // How many characters fit in a line; 80 when nobody can tell.
  method {:extern "Plus.TerminalExterns", "WindowWidth"} {:axiom} WindowWidth() returns (columns: nat)
    ensures columns > 0

  // A line that is not shown while it is typed. None at the end of the input.
  method {:extern "Plus.TerminalExterns", "ReadSecret"} ReadSecret() returns (r: Result<Option<string>, Console.Error>)

  // https://no-color.org, https://force-color.org
  function WantsColors(isTerminal: bool, variables: map<string, string>): bool {
    if Says(variables, "NO_COLOR") then false
    else if Says(variables, "FORCE_COLOR") then variables["FORCE_COLOR"] != "0"
    else isTerminal && !("TERM" in variables && variables["TERM"] == "dumb")
  }

  predicate Says(variables: map<string, string>, name: string) { name in variables && variables[name] != "" }

  method HasColors(stream: Stream) returns (r: bool) {
    var isTerminal := IsTerminal(stream);
    var variables := map[];
    for i := 0 to 3 {
      var name := ["NO_COLOR", "FORCE_COLOR", "TERM"][i];
      var value := Env.Get(name);
      if value.Some? { variables := variables[name := value.value]; }
    }
    return WantsColors(isTerminal, variables);
  }

  // ---------------------------------------------------------------- printing

  method Print(pieces: seq<Piece>) {
    var colors := HasColors(StandardOutput);
    var _ := Console.Write(Render(pieces, colors));
  }

  method PrintLine(pieces: seq<Piece>) { Print(pieces + [T("\n")]); }

  // On standard error: for what is not the result of the program.
  method PrintError(pieces: seq<Piece>) {
    var colors := HasColors(StandardError);
    var _ := Console.WriteError(Render(pieces + [T("\n")], colors));
  }

  // ---------------------------------------------------------------- questions
  // On standard error, so the result of the program can go to a file. Failure says that there is nobody to answer.

  const NoAnswer := "there is no answer: the input has ended"

  method Question(pieces: seq<Piece>) {
    var colors := HasColors(StandardError);
    var _ := Console.WriteError(Render(pieces, colors));
  }

  method Answer() returns (r: Result<string, string>) {
    var line := Console.ReadLine();
    match line
    case Success(Some(text)) => return Success(Text.Trim(text));
    case Success(None) => return Failure(NoAnswer);
    case Failure(_) => return Failure("there is no answer: the input cannot be read");
  }

  // Again until there is something, or `usual` for no answer.
  method Ask(question: string, usual: string := "") returns (r: Result<string, string>)
    ensures r.Success? && usual != "" ==> r.value != ""
    decreases *
  {
    while true
      decreases *
    {
      Question([T(question).Bold()] + (if usual == "" then [] else [T(" (" + usual + ")").Dim()]) + [T(" ")]);
      var answer :- Answer();
      if answer != "" { return Success(answer); }
      if usual != "" { return Success(usual); }
    }
  }

  // Yes or no.
  method Confirm(question: string, usual: bool := false) returns (r: Result<bool, string>)
    decreases *
  {
    while true
      decreases *
    {
      Question([T(question).Bold(), T(if usual then " (Y/n) " else " (y/N) ").Dim()]);
      var answer :- Answer();
      match Text.ToLowerAscii(answer)
      case "" => return Success(usual);
      case "y" => return Success(true);
      case "yes" => return Success(true);
      case "n" => return Success(false);
      case "no" => return Success(false);
      case _ => Question([T("y or n, please.\n").Dim()]);
    }
  }

  // Which of them, by its number or its name: always one that there is.
  method Choose(question: string, options: seq<string>) returns (r: Result<nat, string>)
    requires options != []
    ensures r.Success? ==> r.value < |options|
    decreases *
  {
    Question([T(question + "\n").Bold()]);
    for i := 0 to |options| { Question([T("  " + Format.Nat(i + 1) + ") ").Cyan(), T(options[i] + "\n")]); }
    while true
      decreases *
    {
      Question([T("1 to " + Format.Nat(|options|) + ": ").Dim()]);
      var answer :- Answer();
      match Parse.Nat(answer) {
        case Success(n) => if 1 <= n <= |options| { return Success(n - 1); }
        case Failure(_) => for i := 0 to |options| { if options[i] == answer { return Success(i); } }
      }
    }
  }

  // A password: what is typed is not shown, and an empty one is an answer too.
  method Secret(question: string) returns (r: Result<string, string>) {
    Question([T(question).Bold(), T(" ")]);
    var line := ReadSecret();
    match line
    case Success(Some(text)) => return Success(text);
    case Success(None) => return Failure(NoAnswer);
    case Failure(_) => return Failure("there is no answer: the input cannot be read");
  }

  // ---------------------------------------------------------------- proofs

  // What a terminal shows of a text with codes for styles: all but the codes.
  ghost function Shown(s: string): string
    decreases |s|
  {
    if s == "" then ""
    else if s[0] == Escape then Shown(s[EndOfCode(s, 0)..])
    else [s[0]] + Shown(s[1..])
  }

  // Behind the m of a code.
  ghost function EndOfCode(s: string, i: nat): (end: nat)
    requires i < |s|
    ensures i < end <= |s|
    decreases |s| - i
  { if s[i] == 'm' || i + 1 == |s| then i + 1 else EndOfCode(s, i + 1) }

  // With colours one sees the same text as without them, and that has no control characters but lines and tabs: whatever the texts are, the only codes are
  // those of the styles.
  lemma ShowsWhatWasSaid(pieces: seq<Piece>)
    ensures Shown(Render(pieces, true)) == Render(pieces, false)
    ensures forall c <- Render(pieces, false) :: IsShown(c)
    decreases |pieces|
  {
    if pieces != [] {
      var piece, rest := pieces[0], Render(pieces[1..], true);
      ShowsWhatWasSaid(pieces[1..]);
      var codes, text := CodesOf(piece.style), Clean(piece.text);
      if codes != [] && piece.text != "" {
        assert RenderPiece(piece, true) + rest == Code(codes) + (text + (Code([0]) + rest));
        ShownCode(codes, text + (Code([0]) + rest));
        ShownText(text, Code([0]) + rest);
        ShownCode([0], rest);
      } else { ShownText(text, rest); }
    }
  }

  lemma ShownText(text: string, rest: string)
    requires forall c <- text :: IsShown(c)
    ensures Shown(text + rest) == text + Shown(rest)
    decreases |text|
  {
    if text == "" { assert text + rest == rest; }
    else { assert IsShown(text[0]); assert (text + rest)[1..] == text[1..] + rest; ShownText(text[1..], rest); }
  }

  lemma ShownCode(numbers: seq<nat>, rest: string)
    ensures Shown(Code(numbers) + rest) == Shown(rest)
  {
    var code := Code(numbers);
    var s := code + rest;
    var inner := Numbers(numbers);
    forall k | 0 <= k < |code| - 1 ensures s[k] != 'm' { assert s[k] == code[k]; if k >= 2 { assert code[k] == inner[k - 2] && inner[k - 2] in inner; } }
    assert s[|code| - 1] == 'm';
    EndIs(s, 0, |code| - 1);
    assert s[|code|..] == rest;
  }

  lemma EndIs(s: string, i: nat, m: nat)
    requires i <= m < |s| && s[m] == 'm' && forall k | i <= k < m :: s[k] != 'm'
    ensures EndOfCode(s, i) == m + 1
    decreases m - i
  { if i < m { EndIs(s, i + 1, m); } }

  lemma WidthOfBoth(a: string, b: string)
    ensures Width(a + b) == Width(a) + Width(b)
    decreases |b|
  {
    if b == "" { assert a + b == a; }
    else { var front := b[..|b| - 1]; assert (a + b)[..|a + b| - 1] == a + front; WidthOfBoth(a, front); }
  }

  lemma WidthOfRepeated(c: char, n: nat)
    requires Columns(c) == 1
    ensures Width(Text.Repeat(c, n)) == n
    decreases n
  { if n > 0 { assert Text.Repeat(c, n)[..n - 1] == Text.Repeat(c, n - 1); WidthOfRepeated(c, n - 1); } }

  lemma WidthOfPadded(text: string, n: nat)
    ensures Width(text + Text.Repeat(' ', n)) == Width(text) + n == Width(Text.Repeat(' ', n) + text)
  { WidthOfRepeated(' ', n); WidthOfBoth(text, Text.Repeat(' ', n)); WidthOfBoth(Text.Repeat(' ', n), text); }

  lemma Less(width: nat, done: nat, total: nat)
    requires total > 0 && done < total
    ensures width * done / total <= width
  { assert width * done <= width * total; if width * done / total > width { assert width * done >= total * (width * done / total) >= total * (width + 1); } }
}
