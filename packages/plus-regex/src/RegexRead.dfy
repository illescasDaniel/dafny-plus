// Finds the first match in a text: with the table, or step by step when a pattern has too many lists for one.
module Plus.RegexRead {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened RegexRules
  import opened RegexSteps
  import opened RegexTable
  import opened RegexScan

  // One step: what can still come, and before that what was found.
  lemma OneStep(auto: Auto, states: seq<nat>, marks: seq<Marks>, s: string, i: nat, size: nat, old_: seq<Run>)
    requires auto.Valid() && i <= |s| && AreRests(states, |auto.rules|) && AreMarks(marks, states, size)
    ensures var step := StepOf(auto, states, AroundOf(s, i));
      && (i == |s| ==> step.states == [])
      && AreMarks(NewMarks(marks, step.from, i), step.states, size)
      && First(Flat(auto, states, marks, s, i) + old_)
         == First((if i == |s| then [] else Flat(auto, step.states, NewMarks(marks, step.from, i), s, i + 1)) + if step.stop.Some? then StopRuns(marks, step.stop, i) else old_)
  {
    var step := StepOf(auto, states, AroundOf(s, i));
    StepIsRight(auto, states, marks, s, i, size);
    if i == |s| { NothingAtEnd(auto, states, AroundOf(s, i), 0, Step([], [], None)); }
    var next := if i == |s| then [] else Flat(auto, step.states, NewMarks(marks, step.from, i), s, i + 1);
    var stop := StopRuns(marks, step.stop, i);
    SameFirst(Flat(auto, states, marks, s, i), next + stop, old_);
    if step.stop.None? { assert next + stop == next; } else { FirstOfThree(next, stop, old_); }
  }

  lemma SameFirst(a: seq<Run>, b: seq<Run>, c: seq<Run>)
    requires First(a) == First(b)
    ensures First(a + c) == First(b + c)
  {}

  lemma FirstOfThree(a: seq<Run>, b: seq<Run>, c: seq<Run>)
    requires b != []
    ensures First(a + b + c) == First(a + b)
  {}

  lemma NothingAtEnd(auto: Auto, states: seq<nat>, a: Around, t: nat, done: Step)
    requires auto.Valid() && t <= |states| && AreRests(states, |auto.rules|) && IsStep(done, |auto.rules|, |states|)
    requires a.next.None? && done.states == []
    ensures Steps(auto, states, a, t, done).states == []
    decreases |states| - t
  { if t < |states| && done.stop.None? { NothingInRules(auto, states, a, t, 0, done); NothingAtEnd(auto, states, a, t + 1, StepRules(auto, states, a, t, 0, done)); } }

  lemma NothingInRules(auto: Auto, states: seq<nat>, a: Around, t: nat, j: nat, done: Step)
    requires auto.Valid() && t < |states| && AreRests(states, |auto.rules|) && IsStep(done, |auto.rules|, |states|)
    requires j <= |auto.rules[states[t]]| && done.stop.None? && a.next.None? && done.states == []
    ensures StepRules(auto, states, a, t, j, done).states == []
    decreases |auto.rules[states[t]]| - j
  { if j < |auto.rules[states[t]]| { assert auto.AreRules(auto.rules[states[t]], HeadsOf(auto.rests[states[t]])); NothingInRules(auto, states, a, t, j + 1, done); } }

  // At the beginning there is one list, with only the pattern itself.
  lemma AtFirst(auto: Auto, s: string, i: nat, marks: Marks)
    requires auto.Valid() && i <= |s|
    ensures AreRests([0], |auto.rules|) && Flat(auto, [0], [marks], s, i) + [] == RunsOf(auto.rests[0], s, i, marks)
  { assert Flat(auto, [], [], s, i) == []; assert [0 as nat][1..] == [] && [marks][1..] == []; }

  lemma StaysSame(kept: seq<Marks>, from: seq<(nat, seq<nat>)>, moves: seq<Move>, i: nat)
    requires |moves| == |from| <= |kept| && (forall j | 0 <= j < |from| :: from[j].0 < |kept|) && Stays(moves) && forall j | 0 <= j < |from| :: IsMove(moves[j], from[j])
    ensures NewMarks(kept, from, i) == kept[..|from|]
  { forall j | 0 <= j < |from| ensures NewMarks(kept, from, i)[j] == kept[j] { assert moves[j].slots == [] && from[j].1 == []; } }

  // The row begins there in the codes. Hidden: the solver should not multiply in the loop.
  opaque ghost predicate Begins(line: uint32, row: uint32, width: uint32) { line as int == row as int * width as int < Limit }

  method StartRow(ghost auto: Auto, table: Table, s: string, start: nat) returns (line: uint32, ghost row: uint32)
    requires table.Valid(auto) && start <= |s|
    ensures row as int < |table.shapes| && Begins(line, row, table.width)
    ensures table.shapes[row].states == [0] && Fits(HasChecks(auto.rules), table.shapes[row].before, s, start)
  {
    var j := StartOf(s, start);
    var number := table.starts[j];
    row := number;
    assert table.shapes[table.starts[j]] == StartShape(table.hasChecks, j);
    line := LineOf(table, number);
  }

  method LineOf(table: Table, row: uint32) returns (line: uint32)
    requires row as int < |table.rows| == |table.shapes| && table.width > 0 && |table.shapes| * table.width as int < Limit
    ensures Begins(line, row, table.width)
  {
    InRow(row as nat, 0, table.width as nat, |table.rows|);
    reveal Begins();
    line := row * table.width;
  }

  // What a cell and its code, which is at `place` of the row, say about the step that they were made from.
  lemma CellSays(auto: Auto, table: Table, line: uint32, r: uint32, k: nat, place: nat, step: Step)
    requires table.Valid(auto) && Begins(line, r, table.width) && r as int < |table.shapes| && k <= |table.classes.reps| && place < table.width as nat
    requires place == 128 + k || (place < 128 && k == table.classes.ascii[place] as nat)
    requires step == StepOf(auto, table.shapes[r].states, Around(table.shapes[r].before, if k < |table.classes.reps| then Some(table.classes.reps[k]) else None))
    ensures line as nat + place < |table.codes| < Limit
    ensures var cell, code := table.rows[r][k], table.codes[line as nat + place];
      && |cell.moves| == |step.from| == |step.states| < Limit && (forall j | 0 <= j < |cell.moves| :: IsMove(cell.moves[j], step.from[j]) && |step.from[j].1| < Limit)
      && cell.stop.Some? == step.stop.Some? && (cell.stop.Some? ==> IsMove(cell.stop.value, step.stop.value))
      && Begins(code / 4, cell.to, table.width) && cell.to as int < |table.shapes|
      && (step.states != [] && k < |table.classes.reps| ==> table.shapes[cell.to] == Shape(step.states, BeforeOf(table.hasChecks, table.classes.reps[k])))
      && (code % 4 < 2 ==> Stays(cell.moves) && cell.moves != []) && (code % 4 == 0 ==> step.stop.None?) && (code % 4 == 1 ==> step.stop.Some?)
  {
    reveal Begins();
    InRow(r as nat, place, table.width as nat, |table.rows|);
    assert table.CellIsRight(auto, r as nat, k);
    AsManyRows(|table.shapes|, table.width as nat);
    var cell, code := table.rows[r][k], table.codes[line as nat + place];
    assert table.CodeIsRight(r as nat, place, k) by { if place < 128 { var c := table.classes.ascii[place]; } }
    assert code as int == cell.to as int * table.width as int * 4 + KindOf(cell) as int;
    InRow(cell.to as nat, 0, table.width as nat, |table.rows|);
    if step.states != [] && k < |table.classes.reps| { assert table.shapes[cell.to].states == step.states; } else if step.states != [] { NothingAtEnd(auto, table.shapes[r].states, Around(table.shapes[r].before, None), 0, Step([], [], None)); }
  }

  // Where a row begins says which one it is.
  method RowAt(start: uint32, width: uint32, ghost row: uint32) returns (r: uint32)
    requires Begins(start, row, width) && width > 0
    ensures r == row
  {
    reveal Begins();
    r := start / width;
    assert (row as int * width as int) / width as int == row as int by { Divided(row as int, width as int); }
  }

  lemma Divided(a: nat, b: nat)
    requires b > 0
    ensures (a * b) / b == a
  { var q, m := (a * b) / b, (a * b) % b; assert a * b == q * b + m; if q < a { assert (q + 1) * b <= a * b; } else if q > a { assert (a + 1) * b <= q * b; } }

  // The arrays that a search uses, again for each search.
  class Room {
    const size: uint32
    const lines: array2<int32>
    const spare: array2<int32>
    // The match that was found, as marks.
    const best: array<int32>

    ghost predicate Valid() { lines != spare && lines.Length0 == spare.Length0 < 0x10000 && lines.Length1 == spare.Length1 == best.Length == size as int < 0x10000 }

    ghost function Own(): set<object> { {lines, spare, best} }

    constructor(rows: uint32, size: uint32)
      requires rows < 0x10000 && size < 0x10000
      ensures Valid() && fresh(Own()) && lines.Length0 == rows as int && this.size == size
    {
      this.size := size;
      lines := new int32[rows, size];
      spare := new int32[rows, size];
      best := new int32[size];
    }
  }

  // Reads the text once, at most to its end. With `found`, the match is in room.best and ends at `end`.
  method {:isolate_assertions} Scan(ghost auto: Auto, table: Table, s: string, n: uint32, start: uint32, room: Room) returns (found: bool, end: uint32)
    requires table.Valid(auto) && |s| == n as int < 0x7FFF_FFFF && start <= n && room.Valid() && 0 < table.most as int <= room.lines.Length0
    modifies room.Own()
    ensures found == Wanted(auto, s, start as nat, room.size as nat).Some?
    ensures found ==> end as int == Wanted(auto, s, start as nat, room.size as nat).value.end && IsLine(room.best, Wanted(auto, s, start as nat, room.size as nat).value.marks)
  {
    var size, width, codes := room.size, table.width, table.codes;
    var lines, spare := room.lines, room.spare;
    for q: uint32 := 0 to size invariant forall p | 0 <= p < q as int :: lines[0, p] == -1 { lines[0, q] := -1; }
    ghost var wanted := Wanted(auto, s, start as nat, size as nat);
    // The row, as the place where it begins.
    var line; ghost var row;
    line, row := StartRow(auto, table, s, start as nat);
    found, end := false, 0;
    var at := start;
    // A place where it was done, with the cell that says how. Written down only when the lines change.
    var waits, waitLine, waitClass, waitAt := false, 0, 0, 0;
    ghost var waitRow: uint32 := 0;
    ghost var kept: seq<Marks>, best: seq<Run>, slots: seq<nat> := [Blank(size as nat)], [], [];
    var isOver := false;
    AtFirst(auto, s, start as nat, Blank(size as nat));
    while at < n && !isOver
      invariant start <= at <= n && row as int < |table.shapes| && Begins(line, row, width)
      invariant lines != spare && {lines, spare} == {room.lines, room.spare} && AreLines(lines, kept, size as nat)
      invariant !isOver ==> Fits(HasChecks(auto.rules), table.shapes[row].before, s, at as nat) && |table.shapes[row].states| <= |kept|
      invariant !isOver ==> First(Flat(auto, table.shapes[row].states, kept[..|table.shapes[row].states|], s, at as nat) + best) == wanted
      invariant isOver ==> First(best) == wanted
      invariant waits ==> waitRow as int < |table.rows| && Begins(waitLine, waitRow, width) && waitClass as int < |table.classes.reps| && table.rows[waitRow][waitClass].stop.Some?
      invariant waits ==> waitAt < n && IsWaiting(table.rows[waitRow][waitClass].stop.value, slots, kept, waitAt as nat, best)
      invariant !waits ==> if found then |best| == 1 && best[0].end == end as int && IsLine(room.best, best[0].marks) else best == []
      decreases n - at, !isOver
    {
      var c := s[at];
      var place := if c < '\U{80}' then c as uint32 else 128 + table.classes.Of(c);
      ghost var k := table.classes.Of(c);
      ghost var shape := table.shapes[row];
      ghost var marks := kept[..|shape.states|];
      ghost var step := StepOf(auto, shape.states, AroundOf(s, at as nat));
      SameStep(auto, shape.states, shape.before, Some(table.classes.reps[k]), s, at as nat);
      CellSays(auto, table, line, row, k as nat, place as nat, step);
      OneStep(auto, shape.states, marks, s, at as nat, size as nat, best);
      var code := codes[line + place];
      if code % 4 < 2 {
        ghost var cell := table.rows[row][k];
        MovesFit(cell.moves, |step.from|, step, |shape.states|);
        StaysSame(marks, step.from, cell.moves, at as nat);
        assert marks[..|step.from|] == kept[..|step.from|];
        if code % 4 == 1 {
          waits, waitLine, waitClass, waitAt := true, line, table.classes.Of(c), at;
          waitRow := row;
          slots, best := step.stop.value.1, StopRuns(marks, step.stop, at as nat);
        }
        line, row := code / 4, table.rows[row][k].to;
      } else {
        var number := RowAt(line, width, row);
        var cell := table.rows[number][table.classes.Of(c)];
        if cell.stop.Some? {
          Take(room, lines, cell.stop.value, at, kept, step.stop.value.1);
          best := StopRuns(marks, step.stop, at as nat);
          found, end, waits := true, at, false;
        } else if waits {
          var waitNumber := RowAt(waitLine, width, waitRow);
          Take(room, lines, table.rows[waitNumber][waitClass].stop.value, waitAt, kept, slots);
          found, end, waits := true, waitAt, false;
        }
        if |cell.moves| == 0 { isOver := true; }
        else {
          MoveLines(lines, spare, cell.moves, at, kept, step.from, size);
          kept := NewMarks(kept, step.from, at as nat);
          assert kept == NewMarks(marks, step.from, at as nat);
          assert kept[..|step.states|] == kept;
          lines, spare := spare, lines;
          line, row := code / 4, cell.to;
        }
      }
      if !isOver { at := at + 1; }
    }
    if !isOver {
      var number := RowAt(line, width, row);
      var k := width - 129;
      var cell := table.rows[number][k];
      ghost var shape := table.shapes[row];
      ghost var marks := kept[..|shape.states|];
      ghost var step := StepOf(auto, shape.states, AroundOf(s, at as nat));
      SameStep(auto, shape.states, shape.before, None, s, at as nat);
      CellSays(auto, table, line, row, k as nat, 128 + k as nat, step);
      OneStep(auto, shape.states, marks, s, at as nat, size as nat, best);
      if cell.stop.Some? {
        Take(room, lines, cell.stop.value, at, kept, step.stop.value.1);
        best := StopRuns(marks, step.stop, at as nat);
        found, end, waits := true, at, false;
      }
    }
    if waits {
      var waitNumber := RowAt(waitLine, width, waitRow);
      Take(room, lines, table.rows[waitNumber][waitClass].stop.value, waitAt, kept, slots);
      found, end := true, waitAt;
    }
  }

  // Row and class say how it was done at `at`, from the lines as they still are.
  ghost predicate IsWaiting(stop: Move, slots: seq<nat>, kept: seq<Marks>, at: nat, best: seq<Run>) {
    stop.from as int < |kept| && IsMove(stop, (stop.from as nat, slots)) && best == [Run(at, KeptAll(kept[stop.from], slots, at))]
  }

  lemma MovesFit(moves: seq<Move>, count: nat, step: Step, olds: nat)
    requires Stays(moves) && |moves| == |step.from| == count && (forall j | 0 <= j < |moves| :: IsMove(moves[j], step.from[j]))
    requires forall j | 0 <= j < |step.from| :: step.from[j].0 < olds
    ensures count <= olds
  { if count > 0 { assert IsMove(moves[count - 1], step.from[count - 1]); } }

  method Take(room: Room, lines: array2<int32>, stop: Move, at: uint32, ghost kept: seq<Marks>, ghost slots: seq<nat>)
    requires room.Valid() && AreLines(lines, kept, room.size as nat) && stop.from as int < |kept| && IsMove(stop, (stop.from as nat, slots)) && at < 0x7FFF_FFFF
    modifies room.best
    ensures IsLine(room.best, KeptAll(kept[stop.from], slots, at as nat))
  {
    for q: uint32 := 0 to room.size
      invariant forall p | 0 <= p < q as int :: room.best[p] as int == kept[stop.from][p]
    { room.best[q] := lines[stop.from, q]; }
    Keep(room.best, stop.slots, at, kept[stop.from], slots);
  }

  // Whether there is a match at all: ends at the first place where one is done.
  method {:isolate_assertions} IsThere(ghost auto: Auto, table: Table, s: string, n: uint32, start: uint32) returns (found: bool)
    requires table.Valid(auto) && |s| == n as int < 0x7FFF_FFFF && start <= n
    ensures found == Wanted(auto, s, start as nat, 0).Some?
  {
    var width, codes := table.width, table.codes;
    var line; ghost var row;
    line, row := StartRow(auto, table, s, start as nat);
    ghost var marks: seq<Marks> := [Blank(0)];
    ghost var wanted := Wanted(auto, s, start as nat, 0);
    AtFirst(auto, s, start as nat, Blank(0));
    for at := start to n
      invariant row as int < |table.shapes| && Begins(line, row, width)
      invariant Fits(HasChecks(auto.rules), table.shapes[row].before, s, at as nat) && AreMarks(marks, table.shapes[row].states, 0)
      invariant First(Flat(auto, table.shapes[row].states, marks, s, at as nat) + []) == wanted
    {
      var c := s[at];
      var place := if c < '\U{80}' then c as uint32 else 128 + table.classes.Of(c);
      ghost var k := table.classes.Of(c);
      ghost var shape := table.shapes[row];
      ghost var step := StepOf(auto, shape.states, AroundOf(s, at as nat));
      SameStep(auto, shape.states, shape.before, Some(table.classes.reps[k]), s, at as nat);
      CellSays(auto, table, line, row, k as nat, place as nat, step);
      OneStep(auto, shape.states, marks, s, at as nat, 0, []);
      var code := codes[line + place];
      if code % 4 != 0 {
        var number := RowAt(line, width, row);
        var cell := table.rows[number][table.classes.Of(c)];
        if cell.stop.Some? { return true; }
        if |cell.moves| == 0 { return false; }
      }
      marks := NewMarks(marks, step.from, at as nat);
      line, row := code / 4, table.rows[row][k].to;
    }
    var number := RowAt(line, width, row);
    var k := width - 129;
    ghost var shape := table.shapes[row];
    ghost var step := StepOf(auto, shape.states, AroundOf(s, n as nat));
    SameStep(auto, shape.states, shape.before, None, s, n as nat);
    CellSays(auto, table, line, row, k as nat, 128 + k as nat, step);
    OneStep(auto, shape.states, marks, s, n as nat, 0, []);
    return table.rows[number][k].stop.Some?;
  }

  // Without a table: the same, but each step is computed again.
  method {:isolate_assertions} Slowly(auto: Auto, s: string, start: nat, size: nat) returns (r: Option<Run>)
    requires auto.Valid() && start <= |s|
    ensures r == Wanted(auto, s, start, size)
  {
    var states: seq<nat>, marks: seq<Marks>, at := [0], [seq(size, _ => -1)], start;
    var best: seq<Run> := [];
    AtFirst(auto, s, start, Blank(size));
    while at < |s| && states != []
      invariant start <= at <= |s| && AreRests(states, |auto.rules|) && AreMarks(marks, states, size) && |best| <= 1
      invariant First(Flat(auto, states, marks, s, at) + best) == Wanted(auto, s, start, size)
      decreases |s| - at
    {
      var step := StepOf(auto, states, AroundOf(s, at));
      OneStep(auto, states, marks, s, at, size, best);
      if step.stop.Some? { best := [Run(at, KeptAll(marks[step.stop.value.0], step.stop.value.1, at))]; }
      marks := NewMarks(marks, step.from, at);
      states, at := step.states, at + 1;
    }
    if states != [] {
      var step := StepOf(auto, states, AroundOf(s, at));
      OneStep(auto, states, marks, s, at, size, best);
      if step.stop.Some? { best := [Run(at, KeptAll(marks[step.stop.value.0], step.stop.value.1, at))]; }
    }
    return if best == [] then None else Some(best[0]);
  }
}
