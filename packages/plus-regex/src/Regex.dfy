// Plus.Regex: finds, takes apart and replaces text by a pattern, each search in time that grows with the text and not faster. Proved to find what the pattern means.
module Plus.Regex {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened RegexRules
  import opened RegexSteps
  import opened RegexTable
  import opened RegexScan
  import opened RegexRead
  import Parser = RegexParser
  import opened Buffers

  // Text that was found: text[start..end]. groups[0] is all of it, groups[k] what stood in the k-th "(" of the pattern, None when that part was not used.
  datatype Match = Match(start: nat, end: nat, text: string, groups: seq<Option<string>>, names: seq<string>) {
    // The text of a group by its number, "" when there is none.
    function Group(k: nat): string { if k < |groups| && groups[k].Some? then groups[k].value else "" }

    // The same by its name, (?<name>...).
    function Named(name: string): string { if name != "" && name in names then Group(IndexOf(names, name) + 1) else "" }
  }

  // Reads a pattern. A mistake in it says where it is.
  function Parse(pattern: string): Result<Regex, string> {
    var p :- Parser.Parse(pattern);
    Compile(pattern, p.node, p.names)
  }

  // The pattern that finds this text and nothing else.
  function Escape(text: string): string { if text == "" then "" else (if text[0] in "\\^$.|?*+()[]{}-" then ['\\', text[0]] else [text[0]]) + Escape(text[1..]) }

  type Regex = r: Compiled | r.Valid() witness *

  // ---------------------------------------------------------------- a pattern that is ready

  const Anything: Node := Many(OneOf([('\0', '\U{10FFFF}')]), true)
  // From here, and from anywhere after it.
  function Here(node: Node): seq<Node> { [Mark(0), node, Mark(1)] }
  function Search(node: Node): seq<Node> { [Anything] + Here(node) }
  function Whole(node: Node): seq<Node> { Here(node) + [Only(TextEnd)] }

  // Slots 0 and 1 are the match itself, and no group has them.
  predicate HasOwnSlots(node: Node) {
    match node
    case Then(a, b, _) => if HasOwnSlots(a) then HasOwnSlots(b) else false
    case Either(a, b) => if HasOwnSlots(a) then HasOwnSlots(b) else false
    case Many(a, _) => HasOwnSlots(a)
    case Mark(slot) => slot >= 2
    case _ => true
  }

  datatype Engine = Engine(auto: Auto, table: Option<Table>) {
    ghost predicate Valid(nodes: seq<Node>) { auto.Valid() && auto.rests[0] == nodes && (table.Some? ==> table.value.Valid(auto)) }
  }

  function Compile(pattern: string, node: Node, names: seq<string>): (r: Result<Regex, string>) {
    if !HasOwnSlots(node) || |names| >= 1000 then Failure("the pattern has too many groups")
    else
      match AutoOf(Search(node))
      case None => Failure("the pattern is too large")
      case Some(search) =>
        match AutoOf(Whole(node))
        case None => Failure("the pattern is too large")
        case Some(whole) => Success(Compiled(pattern, node, names, Engine(search, TableOf(search)), Engine(whole, TableOf(whole))))
  }

  // Use the type Regex.
  datatype Compiled = Compiled(pattern: string, node: Node, names: seq<string>, search: Engine, whole: Engine) {
    ghost predicate Valid() { HasOwnSlots(node) && |names| < 1000 && search.Valid(Search(node)) && whole.Valid(Whole(node)) }

    // Two for each group, and two for the match.
    function Slots(): nat { 2 * |names| + 2 }

    // The first match from `from` on, and of those that begin there the one that the pattern prefers.
    function Find(text: string, from: nat := 0): (r: Option<Match>)
      requires Valid() && from <= |text|
      ensures r.Some? ==> from <= r.value.start <= r.value.end <= |text| && r.value.text == text[r.value.start..r.value.end]
    {
      FoundIsRight(node, text, from, Slots());
      MatchOf(names, text, First(RunsOf(Search(node), text, from, Blank(Slots()))))
    } by method {
      FoundIsRight(node, text, from, Slots());
      if search.table.Some? && |text| < 0x7FFF_FFFF {
        MostIsPositive(search);
        var room := new Room(search.table.value.most, Slots() as uint32);
        r := FindIn(text, |text| as uint32, from as uint32, room);
      } else {
        var run := Slowly(search.auto, text, from, Slots());
        r := MatchOf(names, text, run);
      }
    }

    // All matches, one after the other. The next one is looked for where the last one ended; after an empty one, a character later.
    function All(text: string): (r: seq<Match>)
      requires Valid()
      ensures FollowUp(r, text, 0)
    { AllFrom(text, 0) } by method {
      if search.table.None? || |text| >= 0x7FFF_FFFF { r := Slower(text); return; }
      FoundIsRight(node, text, 0, Slots());
      MostIsPositive(search);
      var room := new Room(search.table.value.most, Slots() as uint32);
      var out := new Buffer<Match>(16);
      var n, at := |text| as uint32, 0;
      while at <= n
        invariant at <= n + 1 && out.Valid() && fresh(out.Own()) && fresh(room.Own()) && room.Own() !! out.Own()
        invariant out.all + AllFrom(text, at as nat) == AllFrom(text, 0)
        decreases n + 1 - at
      {
        var found := FindIn(text, n, at, room);
        if found.None? { break; }
        ghost var before := out.all;
        out.Put(found.value);
        at := Behind(found.value) as uint32;
        assert before + ([found.value] + AllFrom(text, at as nat)) == out.all + AllFrom(text, at as nat);
      }
      r := out.Contents();
      assert r + [] == r;
      assert AllFrom(text, |text| + 1) == [];
    }

    // The same without a table.
    method Slower(text: string) returns (r: seq<Match>)
      requires Valid()
      ensures r == AllFrom(text, 0)
    {
      var out := new Buffer<Match>(16);
      var at: nat := 0;
      while at <= |text|
        invariant at <= |text| + 1 && out.Valid() && fresh(out.Own()) && out.all + AllFrom(text, at) == AllFrom(text, 0)
        decreases |text| + 1 - at
      {
        var found := Find(text, at);
        if found.None? { break; }
        ghost var before := out.all;
        out.Put(found.value);
        at := Behind(found.value);
        assert before + ([found.value] + AllFrom(text, at)) == out.all + AllFrom(text, at);
      }
      r := out.Contents();
      assert r + [] == r;
    }

    function Behind(m: Match): nat { if m.end > m.start then m.end else m.end + 1 }

    function AllFrom(text: string, from: nat): (r: seq<Match>)
      requires Valid() && from <= |text| + 1
      ensures forall at: nat | at <= from :: FollowUp(r, text, at)
      decreases |text| + 1 - from
    {
      if from > |text| then []
      else
        match Find(text, from)
        case None => []
        case Some(m) => [m] + AllFrom(text, Behind(m))
    }

    // Whether it is somewhere in the text.
    function IsIn(text: string): (r: bool)
      requires Valid()
      ensures r == Find(text).Some?
    {
      FoundIsRight(node, text, 0, Slots());
      SameRunsOf(Search(node), text, 0, Blank(0), Blank(Slots()));
      RunsOf(Search(node), text, 0, Blank(0)) != []
    } by method {
      if search.table.Some? && |text| < 0x7FFF_FFFF { r := IsThere(search.auto, search.table.value, text, |text| as uint32, 0); }
      else { var run := Slowly(search.auto, text, 0, 0); r := run.Some?; }
    }

    // Whether all of the text is as the pattern says.
    function Matches(text: string): (r: bool)
      requires Valid()
      ensures r == Full(text).Some?
      ensures r <==> exists run <- Runs(node, text, 0, Started(|names|)) :: run.end == |text|
    {
      WholeIsRight(node, text, Blank(Slots()));
      SameRunsOf(Whole(node), text, 0, Blank(0), Blank(Slots()));
      RunsOf(Whole(node), text, 0, Blank(0)) != []
    } by method {
      if whole.table.Some? && |text| < 0x7FFF_FFFF { r := IsThere(whole.auto, whole.table.value, text, |text| as uint32, 0); }
      else { var run := Slowly(whole.auto, text, 0, 0); r := run.Some?; }
    }

    // All of the text as one match, for its groups.
    function Full(text: string): (r: Option<Match>)
      requires Valid()
      ensures r.Some? ==> r.value.start == 0 && r.value.end == |text| && r.value.text == text
    {
      WholeIsRight(node, text, Blank(Slots()));
      var all := RunsOf(Whole(node), text, 0, Blank(Slots()));
      assert all != [] ==> all[0] in all;
      MatchOf(names, text, First(all))
    } by method {
      WholeIsRight(node, text, Blank(Slots()));
      assert var all := RunsOf(Whole(node), text, 0, Blank(Slots())); all != [] ==> all[0] in all;
      if whole.table.Some? && |text| < 0x7FFF_FFFF {
        MostIsPositive(whole);
        var room := new Room(whole.table.value.most, Slots() as uint32);
        var found, end := Scan(whole.auto, whole.table.value, text, |text| as uint32, 0, room);
        if !found { return None; }
        var m := MatchIn(names, text, |text| as uint32, room, Wanted(whole.auto, text, 0, Slots()).value);
        return Some(m);
      } else {
        var run := Slowly(whole.auto, text, 0, Slots());
        return MatchOf(names, text, run);
      }
    }

    // With this text in the place of each match, as it is: a $1 in it means nothing.
    function Replace(text: string, new_: string): string
      requires Valid()
    { ReplaceWith(text, _ => new_) }

    // With what the function makes of each match.
    function ReplaceWith(text: string, with_: Match -> string): string
      requires Valid()
    { Rebuilt(text, 0, All(text), with_) }

    // What stands before, between and after the matches: one piece more than there are matches.
    function Split(text: string): (r: seq<string>)
      requires Valid()
      ensures |r| == |All(text)| + 1
    { Pieces(text, 0, All(text)) }

    method FindIn(text: string, n: uint32, from: uint32, room: Room) returns (r: Option<Match>)
      requires Valid() && search.table.Some? && |text| == n as int < 0x7FFF_FFFF && from <= n
      requires room.Valid() && room.size as int == Slots() && room.lines.Length0 >= search.table.value.most as int
      modifies room.Own()
      ensures r == Find(text, from as nat)
    {
      FoundIsRight(node, text, from as nat, Slots());
      MostIsPositive(search);
      var found, end := Scan(search.auto, search.table.value, text, n, from, room);
      ghost var wanted := Wanted(search.auto, text, from as nat, Slots());
      if !found { return None; }
      var m := MatchIn(names, text, n, room, wanted.value);
      return Some(m);
    }
  }

  // They do not touch the text before `at`, nor each other.
  ghost predicate FollowUp(all: seq<Match>, text: string, at: nat) {
    if all == [] then at <= |text| + 1
    else at <= all[0].start <= all[0].end <= |text| && all[0].text == text[all[0].start..all[0].end] && FollowUp(all[1..], text, all[0].end)
  }

  function Rebuilt(text: string, at: nat, all: seq<Match>, with_: Match -> string): string
    requires at <= |text| && FollowUp(all, text, at)
    decreases |all|
  { if all == [] then text[at..] else text[at..all[0].start] + with_(all[0]) + Rebuilt(text, all[0].end, all[1..], with_) } by method {
    var n := Size(text);
    var out := new Buffer<char>(256);
    var now := at as uint32;
    ghost var wanted := Rebuilt(text, at, all, with_);
    for i := 0 to |all|
      invariant out.Valid() && fresh(out.Own()) && now <= n && FollowUp(all[i..], text, now as nat)
      invariant out.all + Rebuilt(text, now as nat, all[i..], with_) == wanted
    {
      var m := all[i];
      assert all[i..][0] == m && all[i..][1..] == all[i + 1..];
      ghost var before := out.all;
      out.PutPart(text, now, m.start as uint32);
      out.PutAll(with_(m));
      ghost var rest := Rebuilt(text, m.end, all[i + 1..], with_);
      assert before + (text[now..m.start] + with_(m) + rest) == out.all + rest;
      now := m.end as uint32;
    }
    ghost var before := out.all;
    out.PutPart(text, now, n);
    assert text[now..n] == text[now..];
    var r := out.Contents();
    return r;
  }

  function Pieces(text: string, at: nat, all: seq<Match>): (r: seq<string>)
    requires at <= |text| && FollowUp(all, text, at)
    ensures |r| == |all| + 1
    decreases |all|
  { if all == [] then [text[at..]] else [text[at..all[0].start]] + Pieces(text, all[0].end, all[1..]) } by method {
    var out := new Buffer<string>(16);
    var now: nat := at;
    ghost var wanted := Pieces(text, at, all);
    for i := 0 to |all|
      invariant out.Valid() && fresh(out.Own()) && now <= |text| && FollowUp(all[i..], text, now)
      invariant out.all + Pieces(text, now, all[i..]) == wanted
    {
      var m := all[i];
      assert all[i..][0] == m && all[i..][1..] == all[i + 1..];
      ghost var before := out.all;
      out.Put(text[now..m.start]);
      ghost var rest := Pieces(text, m.end, all[i + 1..]);
      assert before + ([text[now..m.start]] + rest) == out.all + rest;
      now := m.end;
    }
    out.Put(text[now..]);
    r := out.Contents();
  }

  // The pieces with the matches between them are the text again.
  lemma SplitIsRight(text: string, at: nat, all: seq<Match>)
    requires at <= |text| && FollowUp(all, text, at)
    ensures Woven(Pieces(text, at, all), all) == text[at..]
    decreases |all|
  {
    if all != [] {
      SplitIsRight(text, all[0].end, all[1..]);
      var rest := Pieces(text, all[0].end, all[1..]);
      assert ([text[at..all[0].start]] + rest)[1..] == rest;
      assert text[at..] == text[at..all[0].start] + text[all[0].start..all[0].end] + text[all[0].end..];
    }
  }

  ghost function Woven(pieces: seq<string>, all: seq<Match>): string
    requires |pieces| == |all| + 1
    decreases |all|
  { if all == [] then pieces[0] else pieces[0] + all[0].text + Woven(pieces[1..], all[1..]) }

  // Each match in the place of itself changes nothing.
  lemma ReplaceItself(text: string, at: nat, all: seq<Match>)
    requires at <= |text| && FollowUp(all, text, at)
    ensures Rebuilt(text, at, all, (m: Match) => m.text) == text[at..]
    decreases |all|
  {
    if all != [] {
      ReplaceItself(text, all[0].end, all[1..]);
      assert text[at..] == text[at..all[0].start] + text[all[0].start..all[0].end] + text[all[0].end..];
    }
  }

  // The marks when a whole text begins.
  ghost function Started(groups: nat): Marks { Kept(Blank(2 * groups + 2), 0, 0) }

  lemma MostIsPositive(engine: Engine)
    requires engine.auto.Valid() && engine.table.Some? && engine.table.value.Valid(engine.auto)
    ensures engine.table.value.most > 0
  { var table := engine.table.value; assert table.shapes[table.starts[0]] == StartShape(table.hasChecks, 0); }

  // What MatchOf says, from the marks in the room.
  method MatchIn(names: seq<string>, text: string, n: uint32, room: Room, ghost run: Run) returns (m: Match)
    requires room.Valid() && IsLine(room.best, run.marks) && |text| == n as int < 0x7FFF_FFFF && |names| < 1000
    requires |run.marks| == 2 * |names| + 2 && 0 <= run.marks[0] <= run.marks[1] <= |text|
    ensures Some(m) == MatchOf(names, text, Some(run))
  {
    var count := |names| as uint32 + 1;
    var groups := new Option<string>[count](_ => None);
    for k: uint32 := 0 to count
      invariant forall j | 0 <= j < k as int :: groups[j] == Piece(text, run.marks[2 * j], run.marks[2 * j + 1])
      invariant forall j | k as int <= j < count as int :: groups[j] == None
    {
      var start, end := room.best[2 * k], room.best[2 * k + 1];
      assert start as int == run.marks[2 * k as int] && end as int == run.marks[2 * k as int + 1];
      if 0 <= start <= end && end as uint32 <= n { groups[k] := Some(text[start..end]); }
    }
    var all := groups[..];
    assert all == MatchOf(names, text, Some(run)).value.groups;
    return Match(room.best[0] as int, room.best[1] as int, all[0].value, all, names);
  }

  function Piece(text: string, start: int, end: int): Option<string> { if 0 <= start <= end <= |text| then Some(text[start..end]) else None }

  function MatchOf(names: seq<string>, text: string, run: Option<Run>): (r: Option<Match>)
    requires run.Some? ==> |run.value.marks| == 2 * |names| + 2 && 0 <= run.value.marks[0] <= run.value.marks[1] <= |text|
  {
    if run.None? then None
    else
      var marks := run.value.marks;
      var groups := seq(|names| + 1, k requires 0 <= k <= |names| => Piece(text, marks[2 * k], marks[2 * k + 1]));
      Some(Match(marks[0], marks[1], text[marks[0]..marks[1]], groups, names))
  }

  // ---------------------------------------------------------------- what is found is the first one

  // Searching is trying from each place, the first one first.
  lemma SearchIsFirst(node: Node, s: string, i: nat, marks: Marks)
    requires i <= |s|
    ensures First(RunsOf(Search(node), s, i, marks)) == FirstFrom(Here(node), s, i, marks)
    decreases |s| - i
  {
    var here := RunsOf(Here(node), s, i, marks);
    assert Search(node)[1..] == Here(node);
    var any := OneOf([('\0', '\U{10FFFF}')]);
    if i < |s| {
      assert In(any.ranges, s[i]) by { assert any.ranges[0] in any.ranges; }
      var rest := Runs(Anything, s, i + 1, marks);
      assert Runs(any, s, i, marks) == [Run(i + 1, marks)];
      assert Onward([Run(i + 1, marks)], Anything, s, i, marks) == rest + Onward([], Anything, s, i, marks) == rest;
      assert Runs(Anything, s, i, marks) == [Run(i, marks)] + rest;
      assert ([Run(i, marks)] + rest)[1..] == rest;
      AfterFrom(rest, Here(node), s, i, i + 1, marks, marks);
      SearchIsFirst(node, s, i + 1, marks);
    } else {
      assert Onward([], Anything, s, i, marks) == [];
      assert Runs(Anything, s, i, marks) == [Run(i, marks)];
      AfterOne(Run(i, marks), Here(node), s, i, marks);
    }
  }

  lemma AfterOne(run: Run, nodes: seq<Node>, s: string, i: nat, marks: Marks)
    requires i <= run.end <= |s| && |run.marks| == |marks|
    ensures After([run], nodes, s, i, marks) == RunsOf(nodes, s, run.end, run.marks)
  { assert [run][1..] == []; assert After([], nodes, s, i, marks) == []; }

  // Slots 0 and 1 stay as they are.
  ghost predicate Keep01(runs: seq<Run>, marks: Marks) { |marks| >= 2 && forall k | 0 <= k < |runs| :: |runs[k].marks| == |marks| && runs[k].marks[0] == marks[0] && runs[k].marks[1] == marks[1] }

  lemma RunsKeep(node: Node, s: string, i: nat, marks: Marks)
    requires i <= |s| && HasOwnSlots(node) && |marks| >= 2
    ensures Keep01(Runs(node, s, i, marks), marks)
    decreases |s| - i, node, 1, 0
  {
    match node
    case Then(first, _, _) => RunsKeep(first, s, i, marks); OnwardKeeps(Runs(first, s, i, marks), node, s, i, marks);
    case Either(first, second) => RunsKeep(first, s, i, marks); RunsKeep(second, s, i, marks);
    case Many(inner, _) => RunsKeep(inner, s, i, marks); OnwardKeeps(Runs(inner, s, i, marks), node, s, i, marks);
    case _ =>
  }

  lemma OnwardKeeps(runs: seq<Run>, node: Node, s: string, i: nat, marks: Marks)
    requires i <= |s| && (node.Then? || node.Many?) && HasOwnSlots(node) && Keep01(runs, marks)
    requires forall r <- runs :: i <= r.end <= |s| && |r.marks| == |marks|
    ensures Keep01(Onward(runs, node, s, i, marks), marks)
    decreases |s| - i, node, 0, |runs|
  {
    if runs != [] {
      if node.Then? { RunsKeep(node.second, s, runs[0].end, runs[0].marks); }
      else if runs[0].end > i { RunsKeep(node, s, runs[0].end, runs[0].marks); }
      OnwardKeeps(runs[1..], node, s, i, marks);
    }
  }

  // From i to its end.
  ghost predicate Spans(run: Run, i: nat) { |run.marks| >= 2 && run.marks[0] == i <= run.end && run.marks[1] == run.end }

  lemma HereSpans(node: Node, s: string, i: nat, marks: Marks)
    requires i <= |s| && HasOwnSlots(node) && |marks| >= 2
    ensures forall r <- RunsOf(Here(node), s, i, marks) :: Spans(r, i)
  {
    var marked := Kept(marks, 0, i);
    var nodes := Here(node);
    assert nodes[1..] == [node, Mark(1)] && nodes[1..][1..] == [Mark(1)];
    assert Runs(nodes[0], s, i, marks) == [Run(i, marked)];
    AfterOne(Run(i, marked), nodes[1..], s, i, marks);
    RunsKeep(node, s, i, marked);
    EndsSpan(Runs(node, s, i, marked), s, i, marked);
  }

  lemma EndsSpan(runs: seq<Run>, s: string, i: nat, marks: Marks)
    requires i <= |s| && Keep01(runs, marks) && marks[0] == i && forall r <- runs :: i <= r.end <= |s| && |r.marks| == |marks|
    ensures forall r <- After(runs, [Mark(1)], s, i, marks) :: Spans(r, i)
  {
    if runs != [] {
      var x := runs[0];
      assert [Mark(1)][1..] == [];
      var last := [Run(x.end, Kept(x.marks, 1, x.end))];
      assert Runs(Mark(1), s, x.end, x.marks) == last;
      assert RunsOf([Mark(1)], s, x.end, x.marks) == last by { AfterNothing(last, s, x.end, x.marks); }
      EndsSpan(runs[1..], s, i, marks);
    }
  }

  lemma FirstSpans(node: Node, s: string, i: nat, marks: Marks)
    requires i <= |s| && HasOwnSlots(node) && |marks| >= 2
    ensures var r := FirstFrom(Here(node), s, i, marks); r.Some? ==> |r.value.marks| == |marks| && i <= r.value.marks[0] <= r.value.marks[1] <= |s| && r.value.marks[1] == r.value.end
    decreases |s| - i
  {
    HereSpans(node, s, i, marks);
    var here := RunsOf(Here(node), s, i, marks);
    if here != [] { assert here[0] in here; } else if i < |s| { FirstSpans(node, s, i + 1, marks); }
  }

  lemma FoundIsRight(node: Node, s: string, i: nat, size: nat)
    requires i <= |s| && HasOwnSlots(node) && size >= 2
    ensures var r := First(RunsOf(Search(node), s, i, Blank(size)));
      r == FirstFrom(Here(node), s, i, Blank(size)) && (r.Some? ==> |r.value.marks| == size && i <= r.value.marks[0] <= r.value.marks[1] <= |s| && r.value.marks[1] == r.value.end)
  { SearchIsFirst(node, s, i, Blank(size)); FirstSpans(node, s, i, Blank(size)); }

  // ---------------------------------------------------------------- the whole text

  // Its end is the end of the text.
  lemma {:isolate_assertions} WholeIsRight(node: Node, s: string, marks: Marks)
    requires HasOwnSlots(node) && |marks| >= 2
    ensures var all := RunsOf(Whole(node), s, 0, marks);
      && (forall r <- all :: Spans(r, 0) && r.end == |s| && |r.marks| == |marks|)
      && (all != [] <==> exists r <- Runs(node, s, 0, Kept(marks, 0, 0)) :: r.end == |s|)
  {
    var here := RunsOf(Here(node), s, 0, marks);
    RunsOfBoth(Here(node), [Only(TextEnd)], s, 0, marks);
    HereSpans(node, s, 0, marks);
    AtTheEnd(here, s, marks);
    HereEnds(node, s, marks);
    var all, runs := RunsOf(Whole(node), s, 0, marks), Runs(node, s, 0, Kept(marks, 0, 0));
    if all != [] {
      assert all[0] in here;
      var k :| 0 <= k < |here| && here[k] == all[0];
      assert runs[k] in runs;
    }
    if r :| r in runs && r.end == |s| {
      var k :| 0 <= k < |runs| && runs[k] == r;
      assert here[k] in here;
      assert here[k] in all;
    }
  }

  lemma AtTheEnd(runs: seq<Run>, s: string, marks: Marks)
    requires forall r <- runs :: 0 <= r.end <= |s| && |r.marks| == |marks|
    ensures var all := After(runs, [Only(TextEnd)], s, 0, marks);
      (forall r <- all :: r in runs && r.end == |s|) && forall r <- runs :: r.end == |s| ==> r in all
  {
    if runs != [] {
      var x := runs[0];
      assert [Only(TextEnd)][1..] == [];
      AfterNothing(Runs(Only(TextEnd), s, x.end, x.marks), s, x.end, x.marks);
      AtTheEnd(runs[1..], s, marks);
    }
  }

  lemma HereEnds(node: Node, s: string, marks: Marks)
    requires HasOwnSlots(node) && |marks| >= 2
    ensures var here, runs := RunsOf(Here(node), s, 0, marks), Runs(node, s, 0, Kept(marks, 0, 0));
      |here| == |runs| && forall k | 0 <= k < |runs| :: here[k].end == runs[k].end
  {
    var marked := Kept(marks, 0, 0);
    var nodes := Here(node);
    assert nodes[1..] == [node, Mark(1)] && nodes[1..][1..] == [Mark(1)];
    AfterOne(Run(0, marked), nodes[1..], s, 0, marks);
    SameEndsAfter(Runs(node, s, 0, marked), s, marked);
  }

  lemma SameEndsAfter(runs: seq<Run>, s: string, marks: Marks)
    requires forall r <- runs :: 0 <= r.end <= |s| && |r.marks| == |marks|
    ensures var all := After(runs, [Mark(1)], s, 0, marks); |all| == |runs| && forall k | 0 <= k < |runs| :: all[k].end == runs[k].end
  {
    if runs != [] {
      var x := runs[0];
      assert [Mark(1)][1..] == [];
      AfterNothing(Runs(Mark(1), s, x.end, x.marks), s, x.end, x.marks);
      SameEndsAfter(runs[1..], s, marks);
    }
  }
}
