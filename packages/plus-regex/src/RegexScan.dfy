// Makes the table of a pattern, and reads texts with it.
module Plus.RegexScan {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened RegexRules
  import opened RegexSteps
  import opened RegexTable
  import opened Buffers

  // ---------------------------------------------------------------- all lists of rests that can come

  // More than that, and texts are read without a table.
  const MostShapes := 1000
  const MostCells := 20000
  // What it may cost to make them, in rules that are looked at.
  const MostLooks := 600_000

  ghost predicate Numbered(index: map<Shape, nat>, shapes: seq<Shape>) { forall x <- index :: index[x] < |shapes| && shapes[index[x]] == x }

  ghost predicate AreShapes(auto: Auto, shapes: seq<Shape>) { |shapes| > 0 && forall r | 0 <= r < |shapes| :: AreRests(shapes[r].states, |auto.rules|) }

  function NextOf(reps: seq<char>, k: nat): Option<char> { if k < |reps| then Some(reps[k]) else None }

  ghost predicate IsCellOf(auto: Auto, reps: seq<char>, hasChecks: bool, shapes: seq<Shape>, shape: Shape, k: nat, cell: Cell)
    requires auto.Valid() && AreRests(shape.states, |auto.rules|)
  {
    var next := NextOf(reps, k);
    IsCell(cell, StepOf(auto, shape.states, Around(shape.before, next)), shapes, if next.Some? then BeforeOf(hasChecks, next.value) else None)
  }

  predicate AreSmall(step: Step) { (forall j | 0 <= j < |step.from| :: step.from[j].0 < Limit && Small(step.from[j].1)) && (step.stop.Some? ==> step.stop.value.0 < Limit && Small(step.stop.value.1)) }

  // A row, from class k on. Lists that are new go to the end of `shapes`. None: too many.
  function RowOf(auto: Auto, reps: seq<char>, hasChecks: bool, shape: Shape, cells: seq<Cell>, shapes: seq<Shape>, index: map<Shape, nat>)
    : (r: Option<(seq<Cell>, seq<Shape>, map<Shape, nat>)>)
    requires auto.Valid() && AreShapes(auto, shapes) && Numbered(index, shapes) && AreRests(shape.states, |auto.rules|) && |cells| <= |reps| + 1
    requires forall k | 0 <= k < |cells| :: IsCellOf(auto, reps, hasChecks, shapes, shape, k, cells[k])
    ensures r.Some? ==> |r.value.0| == |reps| + 1 && AreShapes(auto, r.value.1) && Numbered(r.value.2, r.value.1) && Begins(r.value.1, shapes)
    ensures r.Some? ==> forall k | 0 <= k < |r.value.0| :: IsCellOf(auto, reps, hasChecks, r.value.1, shape, k, r.value.0[k])
    decreases |reps| + 1 - |cells|
  {
    if |cells| == |reps| + 1 then Some((cells, shapes, index))
    else
      var next := NextOf(reps, |cells|);
      var step := StepOf(auto, shape.states, Around(shape.before, next));
      if !AreSmall(step) || |shapes| > MostShapes then None
      else
        var moves := seq(|step.from|, j requires 0 <= j < |step.from| => MoveOf(step.from[j]));
        var stop := if step.stop.Some? then Some(MoveOf(step.stop.value)) else None;
        if step.states == [] then RowOf(auto, reps, hasChecks, shape, cells + [Cell(0, moves, stop)], shapes, index)
        else
          var another := Shape(step.states, if next.Some? then BeforeOf(hasChecks, next.value) else None);
          if another in index then RowOf(auto, reps, hasChecks, shape, cells + [Cell(index[another] as uint32, moves, stop)], shapes, index)
          else
            var more := shapes + [another];
            assert forall k | 0 <= k < |cells| :: IsCellOf(auto, reps, hasChecks, shapes, shape, k, cells[k]) ==> IsCellOf(auto, reps, hasChecks, more, shape, k, cells[k]);
            RowOf(auto, reps, hasChecks, shape, cells + [Cell(|shapes| as uint32, moves, stop)], more, index[another := |shapes|])
  }

  ghost predicate AreRows(auto: Auto, reps: seq<char>, hasChecks: bool, rows: seq<seq<Cell>>, shapes: seq<Shape>)
    requires auto.Valid() && AreShapes(auto, shapes)
  {
    && |rows| <= |shapes| && (forall r | 0 <= r < |rows| :: |rows[r]| == |reps| + 1)
    && forall r, k | 0 <= r < |rows| && 0 <= k < |reps| + 1 :: IsCellOf(auto, reps, hasChecks, shapes, shapes[r], k, rows[r][k])
  }

  function RowsOf(auto: Auto, reps: seq<char>, hasChecks: bool, rows: seq<seq<Cell>>, shapes: seq<Shape>, index: map<Shape, nat>, left: nat := MostLooks)
    : (r: Option<(seq<seq<Cell>>, seq<Shape>)>)
    requires auto.Valid() && AreShapes(auto, shapes) && Numbered(index, shapes) && AreRows(auto, reps, hasChecks, rows, shapes)
    ensures r.Some? ==> var (all, more) := r.value; |all| == |more| <= MostShapes + 1 && AreShapes(auto, more) && Begins(more, shapes) && AreRows(auto, reps, hasChecks, all, more)
    decreases MostShapes + 1 - |rows|
  {
    if |rows| == |shapes| && |shapes| <= MostShapes + 1 then Some((rows, shapes))
    else if |rows| > MostShapes || (|rows| + 1) * (|reps| + 1) > MostCells then None
    else
      var looks := (|reps| + 1) * LooksOf(auto, shapes[|rows|].states);
      if looks > left then None else
      match RowOf(auto, reps, hasChecks, shapes[|rows|], [], shapes, index)
      case None => None
      case Some((row, more, found)) =>
        assert AreRows(auto, reps, hasChecks, rows + [row], more) by {
          forall r, k | 0 <= r < |rows| + 1 && 0 <= k < |reps| + 1 ensures IsCellOf(auto, reps, hasChecks, more, more[r], k, (rows + [row])[r][k]) {
            if r < |rows| { assert IsCellOf(auto, reps, hasChecks, shapes, shapes[r], k, rows[r][k]); }
          }
        }
        RowsOf(auto, reps, hasChecks, rows + [row], more, found, left - looks)
  }

  function CodeOf(cell: Cell, width: uint32): uint32
    requires 0 < width < 0x10_0000
  { if cell.to < 0x1000 && cell.to * width < 0x1000_0000 then cell.to * width * 4 + KindOf(cell) else 0 }

  // One row: first for the characters below 128, then for each class.
  function RowCodes(row: seq<Cell>, ascii: seq<uint32>, width: uint32): (r: seq<uint32>)
    requires 0 < width < 0x10_0000 && forall c | 0 <= c < |ascii| :: ascii[c] as int < |row|
    ensures |r| == |ascii| + |row|
  { seq(|ascii|, c requires 0 <= c < |ascii| => CodeOf(row[ascii[c]], width)) + seq(|row|, k requires 0 <= k < |row| => CodeOf(row[k], width)) } by method {
    var size := Size(row);
    var count := Size(ascii);
    var one := new uint32[size];
    for k: uint32 := 0 to size
      invariant forall q | 0 <= q < k as int :: one[q] == CodeOf(row[q], width)
    { one[k] := CodeOf(row[k], width); }
    var first := new uint32[count];
    for c: uint32 := 0 to count
      invariant forall q | 0 <= q < size as int :: one[q] == CodeOf(row[q], width)
      invariant forall q | 0 <= q < c as int :: first[q] == CodeOf(row[ascii[q]], width)
    { first[c] := one[ascii[c]]; }
    return first[..] + one[..];
  }

  // One row after the other.
  function CodesOf(rows: seq<seq<Cell>>, ascii: seq<uint32>, width: uint32): seq<uint32>
    requires 0 < width < 0x10_0000 && forall r | 0 <= r < |rows| :: forall c | 0 <= c < |ascii| :: ascii[c] as int < |rows[r]|
  { if rows == [] then [] else RowCodes(rows[0], ascii, width) + CodesOf(rows[1..], ascii, width) } by method {
    var out := new Buffer<uint32>(256);
    ghost var all := CodesOf(rows, ascii, width);
    for r := 0 to |rows|
      invariant out.Valid() && fresh(out.Own()) && out.all + CodesOf(rows[r..], ascii, width) == all
    {
      ghost var before := out.all;
      var own := RowCodes(rows[r], ascii, width);
      out.PutAll(own);
      assert rows[r..][1..] == rows[r + 1..];
      assert out.all + CodesOf(rows[r + 1..], ascii, width) == before + (own + CodesOf(rows[r + 1..], ascii, width));
    }
    var codes := out.Contents();
    assert codes + [] == codes;
    return codes;
  }

  lemma CodeAt(rows: seq<seq<Cell>>, ascii: seq<uint32>, width: uint32, r: nat, p: nat)
    requires 0 < width < 0x10_0000 && r < |rows| && p < width as nat && forall r | 0 <= r < |rows| :: |rows[r]| + |ascii| == width as nat && forall c | 0 <= c < |ascii| :: ascii[c] as int < |rows[r]|
    ensures |CodesOf(rows, ascii, width)| == |rows| * width as nat && 0 <= r * width as nat + p < |rows| * width as nat
    ensures CodesOf(rows, ascii, width)[r * width as nat + p] == RowCodes(rows[r], ascii, width)[p]
    decreases |rows|
  {
    var w := width as nat;
    InRow(r, p, w, |rows|);
    var rest := rows[1..];
    assert (|rows| - 1) * w + w == |rows| * w;
    if rest != [] {
      if r > 0 { CodeAt(rest, ascii, width, r - 1, p); assert (r - 1) * w + w == r * w; assert rest[r - 1] == rows[r]; } else { CodeAt(rest, ascii, width, 0, 0); assert 0 * w == 0; }
    } else { assert CodesOf(rest, ascii, width) == []; assert 0 * w == 0; }
  }

  function {:tailrecursion} MostIn(shapes: seq<Shape>, i: nat := 0, most: nat := 0): (n: nat)
    requires i <= |shapes|
    ensures most <= n && forall r | i <= r < |shapes| :: |shapes[r].states| <= n
    decreases |shapes| - i
  { if i == |shapes| then most else MostIn(shapes, i + 1, if |shapes[i].states| > most then |shapes[i].states| else most) }

  function StartShapes(hasChecks: bool): (r: seq<Shape>)
    ensures |r| == (if hasChecks then 4 else 1) && forall j | 0 <= j < |r| :: r[j] == StartShape(hasChecks, j)
  { if hasChecks then [StartShape(true, 0), StartShape(true, 1), StartShape(true, 2), StartShape(true, 3)] else [StartShape(false, 0)] }

  // The table of these rows, when it is not too large.
  function Assembled(classes: Classes, hasChecks: bool, rows: seq<seq<Cell>>, shapes: seq<Shape>): (r: Option<Table>)
    requires classes.Fits() && |rows| == |shapes| && forall r | 0 <= r < |rows| :: |rows[r]| == |classes.reps| + 1
  {
    var most := MostIn(shapes);
    if most >= 0x10000 || |classes.reps| >= 0x10000 || |rows| > MostShapes + 1 || |rows| * (129 + |classes.reps|) >= Limit then None
    else
      var width := 129 + |classes.reps| as uint32;
      assert forall c | 0 <= c < 128 :: classes.ascii[c] as int < |classes.reps|;
      Some(Table(classes, width, hasChecks, CodesOf(rows, classes.ascii, width), rows, if hasChecks then [0, 1, 2, 3] else [0, 0, 0, 0], most as uint32, shapes))
  }

  lemma AsManyRows(rows: nat, width: nat)
    requires width > 0
    ensures rows <= rows * width
  {}

  lemma {:isolate_assertions} AssembledIsValid(auto: Auto, classes: Classes, rows: seq<seq<Cell>>, shapes: seq<Shape>)
    requires auto.Valid() && classes.Valid(AllSets(auto.rules)) && AreShapes(auto, shapes) && |rows| == |shapes|
    requires AreRows(auto, classes.reps, HasChecks(auto.rules), rows, shapes) && Begins(shapes, StartShapes(HasChecks(auto.rules)))
    ensures var r := Assembled(classes, HasChecks(auto.rules), rows, shapes); r.Some? ==> r.value.Valid(auto)
  {
    var hasChecks := HasChecks(auto.rules);
    var r := Assembled(classes, hasChecks, rows, shapes);
    if r.Some? {
      var width, ascii := r.value.width, classes.ascii;
      assert forall c | 0 <= c < 128 :: ascii[c] as int < |classes.reps|;
      CodeAt(rows, ascii, width, 0, 0);
      AsManyRows(|rows|, width as nat);
      forall r_, k | 0 <= r_ < |rows| && 0 <= k < |classes.reps| + 1 ensures r.value.CellIsRight(auto, r_, k) {
        assert IsCellOf(auto, classes.reps, hasChecks, shapes, shapes[r_], k, rows[r_][k]);
      }
      forall r_, p, k | 0 <= r_ < |rows| && 0 <= p < width as nat && 0 <= k < |classes.reps| + 1 && (p == 128 + k || (p < 128 && k == ascii[p] as nat)) ensures r.value.CodeIsRight(r_, p, k) {
        CodeAt(rows, ascii, width, r_, p);
        InRow(r_, p, width as nat, |rows|);
        assert RowCodes(rows[r_], ascii, width)[p] == CodeOf(rows[r_][k], width);
        assert IsCellOf(auto, classes.reps, hasChecks, shapes, shapes[r_], k, rows[r_][k]);
        InRow(rows[r_][k].to as nat, 0, width as nat, |rows|);
      }
      forall j | 0 <= j < 4 ensures r.value.starts[j] as int < |shapes| && shapes[r.value.starts[j]] == StartShape(hasChecks, j) {}
    }
  }

  function TableOf(auto: Auto): (r: Option<Table>)
    requires auto.Valid()
    ensures r.Some? ==> r.value.Valid(auto)
  {
    match ClassesOf(AllSets(auto.rules))
    case None => None
    case Some(classes) =>
      var starts := StartShapes(HasChecks(auto.rules));
      var index := map x | x in starts :: IndexOf(starts, x);
      match RowsOf(auto, classes.reps, HasChecks(auto.rules), [], starts, index)
      case None => None
      case Some((rows, shapes)) => AssembledIsValid(auto, classes, rows, shapes); Assembled(classes, HasChecks(auto.rules), rows, shapes)
  }

  // ---------------------------------------------------------------- reading

  // Lines of marks, as numbers: one line for each rest.
  ghost predicate AreLines(lines: array2<int32>, marks: seq<Marks>, size: nat)
    reads lines
  {
    && |marks| <= lines.Length0 && size == lines.Length1
    && forall t | 0 <= t < |marks| :: |marks[t]| == size && forall q | 0 <= q < size :: lines[t, q] as int == marks[t][q]
  }

  ghost predicate IsLine(line: array<int32>, marks: Marks)
    reads line
  { line.Length == |marks| && forall q | 0 <= q < |marks| :: line[q] as int == marks[q] }

  ghost function Blank(size: nat): Marks { seq(size, _ => -1) }

  // The first run of the pattern from i on.
  ghost function Wanted(auto: Auto, s: string, i: nat, size: nat): Option<Run>
    requires auto.Valid() && i <= |s|
  { First(RunsOf(auto.rests[0], s, i, Blank(size))) }

  // Puts `i` in the slots, one after the other.
  method Keep(line: array<int32>, slots: seq<uint32>, i: uint32, ghost marks: Marks, ghost from: seq<nat>)
    requires IsLine(line, marks) && |slots| == |from| < Limit && i < 0x7FFF_FFFF && forall k | 0 <= k < |from| :: slots[k] as int == from[k]
    modifies line
    ensures IsLine(line, KeptAll(marks, from, i as int))
  {
    ghost var now := marks;
    for k: uint32 := 0 to |slots| as uint32
      invariant IsLine(line, now) && KeptAll(now, from[k..], i as int) == KeptAll(marks, from, i as int)
    {
      if slots[k] as int < line.Length { line[slots[k]] := i as int32; }
      assert from[k..][0] == from[k] && from[k..][1..] == from[k + 1..];
      now := Kept(now, from[k], i as int);
    }
  }

  method KeepIn(lines: array2<int32>, t: uint32, slots: seq<uint32>, i: uint32, ghost marks: Marks, ghost from: seq<nat>)
    requires t as int < lines.Length0 && lines.Length1 == |marks| && (forall q | 0 <= q < |marks| :: lines[t, q] as int == marks[q])
    requires |slots| == |from| < Limit && i < 0x7FFF_FFFF && forall k | 0 <= k < |from| :: slots[k] as int == from[k]
    modifies lines
    ensures forall q | 0 <= q < |marks| :: lines[t, q] as int == KeptAll(marks, from, i as int)[q]
    ensures forall u, q | 0 <= u < lines.Length0 && 0 <= q < lines.Length1 && u != t as int :: lines[u, q] == old(lines[u, q])
  {
    ghost var now := marks;
    for k: uint32 := 0 to |slots| as uint32
      invariant |now| == |marks| && (forall q | 0 <= q < |now| :: lines[t, q] as int == now[q]) && KeptAll(now, from[k..], i as int) == KeptAll(marks, from, i as int)
      invariant forall u, q | 0 <= u < lines.Length0 && 0 <= q < lines.Length1 && u != t as int :: lines[u, q] == old(lines[u, q])
    {
      if slots[k] as int < lines.Length1 { lines[t, slots[k]] := i as int32; }
      assert from[k..][0] == from[k] && from[k..][1..] == from[k + 1..];
      now := Kept(now, from[k], i as int);
    }
  }

  // The new lines, from the old ones.
  method MoveLines(old_: array2<int32>, lines: array2<int32>, moves: seq<Move>, i: uint32, ghost marks: seq<Marks>, ghost from: seq<(nat, seq<nat>)>, size: uint32)
    requires old_ != lines && AreLines(old_, marks, size as nat) && lines.Length0 == old_.Length0 && lines.Length1 == size as int && i < 0x7FFF_FFFF
    requires |moves| == |from| < Limit && |from| <= lines.Length0 && (forall j | 0 <= j < |from| :: from[j].0 < |marks| && |from[j].1| < Limit && IsMove(moves[j], from[j]))
    modifies lines
    ensures AreLines(lines, NewMarks(marks, from, i as nat), size as nat)
  {
    ghost var all := NewMarks(marks, from, i as nat);
    for j: uint32 := 0 to |moves| as uint32
      invariant forall t | 0 <= t < j as int :: forall q | 0 <= q < size as int :: lines[t, q] as int == all[t][q]
    {
      var move := moves[j];
      assert IsMove(move, from[j]);
      ghost var one := marks[from[j].0];
      for q: uint32 := 0 to size
        invariant forall t | 0 <= t < j as int :: forall q | 0 <= q < size as int :: lines[t, q] as int == all[t][q]
        invariant forall p | 0 <= p < q as int :: lines[j, p] as int == one[p]
      { lines[j, q] := old_[move.from, q]; }
      KeepIn(lines, j, move.slots, i, one, from[j].1);
    }
  }
}
