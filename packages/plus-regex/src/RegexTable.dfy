// The steps of a pattern, all of them made before the first text. Then a character costs two lookups: which class it belongs to, and which list of rests
// comes next. Characters are in one class when no part of the pattern tells them apart.
module Plus.RegexTable {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened RegexRules
  import opened RegexSteps
  import opened Buffers

  // ---------------------------------------------------------------- numbered rests

  const MostRests := 5000
  // What it may cost to find them, in heads that are made or copied.
  const MostWork := 200_000

  ghost predicate Begins<T>(all: seq<T>, some: seq<T>) { |some| <= |all| && forall k | 0 <= k < |some| :: all[k] == some[k] }

  function IndexOf<T(==)>(all: seq<T>, x: T): (k: nat)
    requires x in all
    ensures k < |all| && all[k] == x
  { if all[0] == x then 0 else 1 + IndexOf(all[1..], x) } by method {
    k := 0;
    while all[k] != x invariant k < |all| && x in all[k..] && k + IndexOf(all[k..], x) == IndexOf(all, x) decreases |all| - k { assert all[k..][1..] == all[k + 1..]; k := k + 1; }
  }

  // By the key of a rest, a number that is worth a look.
  ghost predicate AreNumbers(index: map<Key, nat>, rests: seq<seq<Node>>) { forall x <- index :: index[x] < |rests| }

  ghost predicate RulesHold(rules: seq<seq<Rule>>, rests: seq<seq<Node>>) {
    |rules| <= |rests| && forall k | 0 <= k < |rules| :: Auto([], rests).AreRules(rules[k], HeadsOf(rests[k]))
  }

  // The rules of these heads, after the ones that are done. Rests that are new go to the end.
  function {:tailrecursion} RulesOf(heads: seq<Head>, rests: seq<seq<Node>>, index: map<Key, nat>, done: seq<Rule> := [])
    : (r: (seq<Rule>, seq<seq<Node>>, map<Key, nat>))
    requires AreNumbers(index, rests) && |done| <= |heads| && forall k | 0 <= k < |done| :: Auto([], rests).IsRule(done[k], heads[k])
    ensures AreNumbers(r.2, r.1) && Begins(r.1, rests) && Auto([], r.1).AreRules(r.0, heads)
    decreases |heads| - |done|
  {
    if |done| == |heads| then (done, rests, index)
    else
      var h := heads[|done|];
      if h.Done? then RulesOf(heads, rests, index, done + [Rule(h.checks, h.slots, [], -1)]) else
      var key := KeyOfAll(h.rest);
      if key in index && rests[index[key]] == h.rest then RulesOf(heads, rests, index, done + [Rule(h.checks, h.slots, h.ranges, index[key])])
      else
        var more := rests + [h.rest];
        assert forall k | 0 <= k < |done| :: Auto([], rests).IsRule(done[k], heads[k]) ==> Auto([], more).IsRule(done[k], heads[k]);
        RulesOf(heads, more, index[key := |rests|], done + [Rule(h.checks, h.slots, h.ranges, |rests|)])
  }

  // All rests that can come after `start`. None: there are too many.
  function AutoOf(start: seq<Node>): (r: Option<Auto>)
    ensures r.Some? ==> r.value.Valid() && r.value.rests[0] == start
  { AutoFrom([start], map[KeyOfAll(start) := 0], [], MostWork) }

  function {:tailrecursion} AutoFrom(rests: seq<seq<Node>>, index: map<Key, nat>, rules: seq<seq<Rule>>, left: nat): (r: Option<Auto>)
    requires |rests| > 0 && AreNumbers(index, rests) && RulesHold(rules, rests)
    ensures r.Some? ==> r.value.Valid() && r.value.rests[0] == rests[0]
    decreases MostRests - |rules|
  {
    if |rules| == |rests| then
      assert forall k | 0 <= k < |rules| :: Auto([], rests).AreRules(rules[k], HeadsOf(rests[k])) ==> Auto(rules, rests).AreRules(rules[k], HeadsOf(rests[k]));
      Some(Auto(rules, rests))
    else if |rests| > MostRests then None
    else
      var work := WorkOf(rests[|rules|]);
      if work > left then None
      else
        var (own, more, places) := RulesOf(HeadsOf(rests[|rules|]), rests, index);
        assert RulesHold(rules + [own], more) by { StillRight(rules, rests, more); }
        AutoFrom(more, places, rules + [own], left - work)
  }

  lemma StillRight(rules: seq<seq<Rule>>, rests: seq<seq<Node>>, more: seq<seq<Node>>)
    requires RulesHold(rules, rests) && Begins(more, rests)
    ensures RulesHold(rules, more)
  {
    forall k | 0 <= k < |rules| ensures Auto([], more).AreRules(rules[k], HeadsOf(more[k])) {
      assert more[k] == rests[k];
      var heads := HeadsOf(rests[k]);
      forall j | 0 <= j < |rules[k]| ensures Auto([], more).IsRule(rules[k][j], heads[j]) {
        assert Auto([], rests).IsRule(rules[k][j], heads[j]);
        if !heads[j].Done? { assert more[rules[k][j].to] == rests[rules[k][j].to]; }
      }
    }
  }

  // What there will be, before it is made: heads that eat, heads that are done, how often a head is copied, and nodes. (a?|b?)(a?|b?)... doubles the
  // heads each time.
  datatype Cost = Cost(eat: nat, done: nat, copies: nat) {
    function Or(b: Cost): Cost { Cost(eat + b.eat, done + b.done, copies + b.copies + 1) }
  }

  function WorkOf(nodes: seq<Node>): nat { var all := CostOf(nodes); 10 + all.eat + all.done + all.copies }

  // Only as far as something can come first.
  function CostOf(nodes: seq<Node>): Cost {
    if nodes == [] then Cost(0, 1, 0)
    else
      var a := CostIn(nodes[0]);
      if a.done == 0 then Cost(a.eat, 0, a.copies + a.eat) else var b := CostOf(nodes[1..]); Cost(a.eat + a.done * b.eat, a.done * b.done, a.copies + b.copies + a.eat + a.done * (b.eat + b.done))
  }

  function CostIn(node: Node): Cost {
    match node
    case OneOf(_) => Cost(1, 0, 0)
    case Then(first, second, _) =>
      var a := CostIn(first);
      if a.done == 0 then Cost(a.eat, 0, a.copies + a.eat) else var b := CostIn(second); Cost(a.eat + a.done * b.eat, a.done * b.done, a.copies + b.copies + a.eat + a.done * (b.eat + b.done))
    case Either(first, second) => CostIn(first).Or(CostIn(second))
    case Many(inner, _) => var a := CostIn(inner); Cost(a.eat, 1, a.copies + a.eat)
    case _ => Cost(0, 1, 0)
  }

  // ---------------------------------------------------------------- classes of characters

  const WordRanges: Ranges := [('0', '9'), ('A', 'Z'), ('_', '_'), ('a', 'z')]
  const LineRanges: Ranges := [('\n', '\n')]

  predicate AreAlike(c: char, d: char, sets: seq<Ranges>) { forall k | 0 <= k < |sets| :: In(sets[k], c) == In(sets[k], d) }

  // All sets of characters that the rules look at.
  ghost predicate AreSets(sets: seq<Ranges>, rules: seq<seq<Rule>>) {
    && (forall k, j | 0 <= k < |rules| && 0 <= j < |rules[k]| :: rules[k][j].to >= 0 ==> rules[k][j].ranges in sets)
    && ((WordRanges in sets && LineRanges in sets) || forall k, j | 0 <= k < |rules| && 0 <= j < |rules[k]| :: rules[k][j].checks == [])
  }

  // What a check sees of a character.
  function Plain(c: char): char { if c == '\n' then c else if IsWord(c) then 'a' else ' ' }

  lemma SameHere(check: Check, a: Around, b: Around)
    requires a.before.Some? == b.before.Some? && a.next.Some? == b.next.Some?
    requires a.before.Some? ==> Plain(a.before.value) == Plain(b.before.value)
    requires a.next.Some? ==> Plain(a.next.value) == Plain(b.next.value)
    ensures HoldsIn(check, a) == HoldsIn(check, b)
  {}

  // The checks and characters of a rule go the same way in both places.
  ghost predicate SameFor(rule: Rule, a: Around, b: Around) {
    && AllHoldIn(rule.checks, a) == AllHoldIn(rule.checks, b) && a.next.Some? == b.next.Some?
    && (rule.to >= 0 && a.next.Some? ==> In(rule.ranges, a.next.value) == In(rule.ranges, b.next.value))
  }

  lemma SameStepRules(auto: Auto, states: seq<nat>, a: Around, b: Around, t: nat, j: nat, done: Step)
    requires auto.Valid() && t < |states| && AreRests(states, |auto.rules|) && IsStep(done, |auto.rules|, |states|)
    requires j <= |auto.rules[states[t]]| && done.stop.None?
    requires forall j | 0 <= j < |auto.rules[states[t]]| :: SameFor(auto.rules[states[t]][j], a, b)
    ensures StepRules(auto, states, a, t, j, done) == StepRules(auto, states, b, t, j, done)
    decreases |auto.rules[states[t]]| - j
  {
    if j < |auto.rules[states[t]]| {
      var rule := auto.rules[states[t]][j];
      assert SameFor(rule, a, b);
      assert auto.AreRules(auto.rules[states[t]], HeadsOf(auto.rests[states[t]]));
      if !AllHoldIn(rule.checks, a) { SameStepRules(auto, states, a, b, t, j + 1, done); }
      else if rule.to < 0 {}
      else if a.next.None? || !In(rule.ranges, a.next.value) || rule.to in done.states { SameStepRules(auto, states, a, b, t, j + 1, done); }
      else { SameStepRules(auto, states, a, b, t, j + 1, done.(states := done.states + [rule.to], from := done.from + [(t, rule.slots)])); }
    }
  }

  lemma SameSteps(auto: Auto, states: seq<nat>, a: Around, b: Around, t: nat, done: Step)
    requires auto.Valid() && t <= |states| && AreRests(states, |auto.rules|) && IsStep(done, |auto.rules|, |states|)
    requires forall k, j | 0 <= k < |auto.rules| && 0 <= j < |auto.rules[k]| :: SameFor(auto.rules[k][j], a, b)
    ensures Steps(auto, states, a, t, done) == Steps(auto, states, b, t, done)
    decreases |states| - t
  {
    if t < |states| && done.stop.None? {
      SameStepRules(auto, states, a, b, t, 0, done);
      SameSteps(auto, states, a, b, t + 1, StepRules(auto, states, a, t, 0, done));
    }
  }

  // ---------------------------------------------------------------- from a character to its class

  // Class of[j] has the characters from cuts[j] to just before the next cut. `reps`: one character of each class.
  datatype Classes = Classes(ascii: seq<uint32>, cuts: seq<uint32>, of: seq<uint32>, reps: seq<char>) {
    ghost predicate Fits() {
      && 0 < |cuts| == |of| < 0x1000_0000 && cuts[0] == 0 && |ascii| == 128 && |reps| < 0x1000_0000
      && (forall j | 0 <= j < |of| :: of[j] as int < |reps|)
      && forall c | 0 <= c < 128 :: ascii[c] == of[PlaceOf(cuts, c as uint32)]
    }

    ghost predicate Valid(sets: seq<Ranges>) { Fits() && forall c: char :: AreAlike(c, reps[Of(c)], sets) }

    function Of(c: char): (k: uint32)
      requires Fits()
      ensures k as int < |reps|
    { if c < '\U{80}' then ascii[c as uint32] else of[PlaceOf(cuts, c as uint32)] }
  }

  // The last of `cuts`, which are in order, that is not after x.
  function PlaceOf(cuts: seq<uint32>, x: uint32): (j: uint32)
    requires 0 < |cuts| < 0x1000_0000 && cuts[0] == 0
    ensures j as int < |cuts| && cuts[j] <= x && (j as int + 1 < |cuts| ==> x < cuts[j + 1])
  { PlaceFrom(cuts, x, 0) }

  function PlaceFrom(cuts: seq<uint32>, x: uint32, i: uint32): (j: uint32)
    requires i as int < |cuts| < 0x1000_0000 && cuts[i] <= x
    ensures j as int < |cuts| && cuts[j] <= x && (j as int + 1 < |cuts| ==> x < cuts[j + 1])
    decreases |cuts| - i as int
  { if i + 1 < |cuts| as uint32 && cuts[i + 1] <= x then PlaceFrom(cuts, x, i + 1) else i }

  // Where some set of these begins, or has just ended.
  ghost predicate HasCuts(cuts: seq<uint32>, sets: seq<Ranges>) {
    forall k, r | 0 <= k < |sets| && r in sets[k] :: r.0 as uint32 in cuts && r.1 as uint32 + 1 in cuts
  }

  lemma NoCutBetween(c: char, d: char, sets: seq<Ranges>, cuts: seq<uint32>)
    requires HasCuts(cuts, sets) && d <= c && forall x <- cuts :: x <= d as uint32 || x > c as uint32
    ensures AreAlike(c, d, sets)
  {
    forall k | 0 <= k < |sets| ensures In(sets[k], c) == In(sets[k], d) {
      forall r <- sets[k] ensures (r.0 <= c <= r.1) == (r.0 <= d <= r.1) { assert r.0 as uint32 in cuts && r.1 as uint32 + 1 in cuts; }
    }
  }

  // ---------------------------------------------------------------- making the classes

  ghost predicate InOrder(cuts: seq<uint32>) { forall i, j | 0 <= i < j < |cuts| :: cuts[i] < cuts[j] }

  // With x, in its place.
  function WithCut(cuts: seq<uint32>, x: uint32): (r: seq<uint32>)
    requires InOrder(cuts)
    ensures InOrder(r) && forall y :: y in r <==> y in cuts || y == x
  {
    if cuts == [] then [x]
    else if x < cuts[0] then [x] + cuts
    else if x == cuts[0] then cuts
    else
      assert forall y <- cuts[1..] :: cuts[0] < y;
      assert forall y :: y in cuts <==> y == cuts[0] || y in cuts[1..];
      var r := WithCut(cuts[1..], x);
      assert InOrder([cuts[0]] + r) by {
        forall i, j | 0 <= i < j < |[cuts[0]] + r| ensures ([cuts[0]] + r)[i] < ([cuts[0]] + r)[j] { assert ([cuts[0]] + r)[j] == r[j - 1] && r[j - 1] in r; }
      }
      [cuts[0]] + r
  } by method {
    var n := Size(cuts);
    var i: uint32 := 0;
    while i < n && cuts[i] < x
      invariant i <= n && WithCut(cuts, x) == cuts[..i] + WithCut(cuts[i..], x)
    { assert cuts[i..][1..] == cuts[i + 1..] && cuts[i..][0] == cuts[i]; i := i + 1; }
    if i < n && cuts[i] == x { assert cuts[..i] + cuts[i..] == cuts; return cuts; }
    assert cuts[..i] + [x] + cuts[i..] == cuts[..i] + ([x] + cuts[i..]);
    return cuts[..i] + [x] + cuts[i..];
  }

  function CutsOfRanges(ranges: Ranges, cuts: seq<uint32>): (r: seq<uint32>)
    requires InOrder(cuts)
    ensures InOrder(r) && (forall y <- cuts :: y in r) && forall x <- ranges :: x.0 as uint32 in r && x.1 as uint32 + 1 in r
  { if ranges == [] then cuts else CutsOfRanges(ranges[1..], WithCut(WithCut(cuts, ranges[0].0 as uint32), ranges[0].1 as uint32 + 1)) }

  function CutsOf(sets: seq<Ranges>, cuts: seq<uint32>): (r: seq<uint32>)
    requires InOrder(cuts)
    ensures InOrder(r) && (forall y <- cuts :: y in r) && HasCuts(r, sets)
  { if sets == [] then cuts else CutsOf(sets[1..], CutsOfRanges(sets[0], cuts)) }

  // The first character from here on. Behind the last one there is none, and any will do.
  function CharFrom(x: uint32): char { if 0xD800 <= x < 0xE000 then '\U{E000}' else if x >= 0x11_0000 then ' ' else x as char }

  // In which of the sets a character is.
  function SeenIn(c: char, sets: seq<Ranges>): (r: seq<bool>)
    ensures |r| == |sets| && forall k | 0 <= k < |sets| :: r[k] == In(sets[k], c)
  { seq(|sets|, k requires 0 <= k < |sets| => In(sets[k], c)) }

  // Each place gets the class of the characters with the same looks, or a new one.
  function {:tailrecursion} Merge(cuts: seq<uint32>, sets: seq<Ranges>, of: seq<uint32>, reps: seq<char>, index: map<seq<bool>, nat> := map[]): (r: (seq<uint32>, seq<char>))
    requires forall x <- index :: index[x] < |reps| && SeenIn(reps[index[x]], sets) == x
    requires |of| <= |cuts| < 0x1000_0000 && |reps| <= |of|
    requires forall j | 0 <= j < |of| :: of[j] as int < |reps| && AreAlike(CharFrom(cuts[j]), reps[of[j]], sets)
    ensures |r.0| == |cuts| && |r.1| <= |cuts|
    ensures forall j | 0 <= j < |cuts| :: r.0[j] as int < |r.1| && AreAlike(CharFrom(cuts[j]), r.1[r.0[j]], sets)
    decreases |cuts| - |of|
  {
    if |of| == |cuts| then (of, reps)
    else
      var c := CharFrom(cuts[|of|]);
      var looks := SeenIn(c, sets);
      if looks in index then
        assert AreAlike(c, reps[index[looks]], sets) by { assert forall k | 0 <= k < |sets| :: looks[k] == SeenIn(reps[index[looks]], sets)[k]; }
        Merge(cuts, sets, of + [index[looks] as uint32], reps, index)
      else Merge(cuts, sets, of + [|reps| as uint32], reps + [c], index[looks := |reps|])
  }

  function ClassesOf(sets: seq<Ranges>): (r: Option<Classes>)
    ensures r.Some? ==> r.value.Valid(sets)
  {
    var cuts := CutsOf(sets, [0]);
    if |cuts| >= 10000 || |cuts| * |sets| > MostWork * 5 then None
    else
      assert cuts[0] == 0 by { assert 0 in [0 as uint32]; assert 0 in cuts; var i :| 0 <= i < |cuts| && cuts[i] == 0; if i > 0 { assert cuts[0] < cuts[i]; } }
      var (of, reps) := Merge(cuts, sets, [], []);
      var r := Classes(seq(128, c requires 0 <= c < 128 => of[PlaceOf(cuts, c as uint32)]), cuts, of, reps);
      assert r.Valid(sets) by { AllAlike(r, sets); }
      Some(r)
  }

  lemma AllAlike(r: Classes, sets: seq<Ranges>)
    requires r.Fits() && InOrder(r.cuts) && HasCuts(r.cuts, sets)
    requires forall j | 0 <= j < |r.cuts| :: AreAlike(CharFrom(r.cuts[j]), r.reps[r.of[j]], sets)
    ensures r.Valid(sets)
  {
    forall c: char ensures AreAlike(c, r.reps[r.Of(c)], sets) {
      var j := PlaceOf(r.cuts, c as uint32);
      var d := CharFrom(r.cuts[j]);
      assert d <= c;
      forall x <- r.cuts ensures x <= d as uint32 || x > c as uint32 {
        var i :| 0 <= i < |r.cuts| && r.cuts[i] == x;
        if i < j as int { assert r.cuts[i] < r.cuts[j]; } else if j as int + 1 < i { assert r.cuts[j + 1] < r.cuts[i]; }
      }
      NoCutBetween(c, d, sets, r.cuts);
    }
  }

  // The sets of characters in the rules, each once.
  function SetsIn(rules: seq<Rule>, sets: seq<Ranges>): (r: seq<Ranges>)
    ensures (forall x <- sets :: x in r) && forall j | 0 <= j < |rules| :: rules[j].to >= 0 ==> rules[j].ranges in r
  {
    if rules == [] then sets
    else SetsIn(rules[1..], if rules[0].to >= 0 && rules[0].ranges !in sets then sets + [rules[0].ranges] else sets)
  }

  function {:tailrecursion} SetsOf(rules: seq<seq<Rule>>, sets: seq<Ranges>, i: nat := 0): (r: seq<Ranges>)
    requires i <= |rules|
    ensures (forall x <- sets :: x in r) && forall k, j | i <= k < |rules| && 0 <= j < |rules[k]| :: rules[k][j].to >= 0 ==> rules[k][j].ranges in r
    decreases |rules| - i
  { if i == |rules| then sets else SetsOf(rules, SetsIn(rules[i], sets), i + 1) }

  predicate {:tailrecursion} HasChecks(rules: seq<seq<Rule>>, i: nat := 0)
    requires i <= |rules|
    ensures !HasChecks(rules, i) ==> forall k, j | i <= k < |rules| && 0 <= j < |rules[k]| :: rules[k][j].checks == []
    decreases |rules| - i
  { if i == |rules| then false else if HasCheck(rules[i], 0) then true else HasChecks(rules, i + 1) }

  predicate {:tailrecursion} HasCheck(rules: seq<Rule>, i: nat)
    requires i <= |rules|
    ensures !HasCheck(rules, i) ==> forall j | i <= j < |rules| :: rules[j].checks == []
    decreases |rules| - i
  { if i == |rules| then false else if rules[i].checks != [] then true else HasCheck(rules, i + 1) }

  function AllSets(rules: seq<seq<Rule>>): (r: seq<Ranges>)
    ensures AreSets(r, rules)
  {
    var extra := if HasChecks(rules) then [WordRanges, LineRanges] else [];
    assert HasChecks(rules) ==> extra[0] in extra && extra[1] in extra;
    SetsOf(rules, extra)
  }

  // ---------------------------------------------------------------- lists of rests, numbered too

  // `before`: what the checks see of the character before, when there are checks.
  datatype Shape = Shape(states: seq<nat>, before: Option<char>)

  // A line of marks comes from this one, and keeps the place in these slots.
  datatype Move = Move(from: uint32, slots: seq<uint32>)
  // A step without its rests: the next list is number `to`.
  datatype Cell = Cell(to: uint32, moves: seq<Move>, stop: Option<Move>)

  ghost predicate IsMove(m: Move, from: (nat, seq<nat>)) {
    m.from as int == from.0 && |m.slots| == |from.1| < Limit && forall i | 0 <= i < |m.slots| :: m.slots[i] as int == from.1[i]
  }

  const Limit: nat := 0x1000_0000

  function MoveOf(from: (nat, seq<nat>)): (m: Move)
    requires from.0 < Limit && Small(from.1)
    ensures IsMove(m, from)
  { Move(from.0 as uint32, seq(|from.1|, i requires 0 <= i < |from.1| => from.1[i] as uint32)) }

  predicate Small(slots: seq<nat>) { |slots| < Limit && forall k | 0 <= k < |slots| :: slots[k] < Limit }

  // Nothing moves: each line of marks stays where it is, and some at the end may go.
  predicate Stays(moves: seq<Move>) { forall j | 0 <= j < |moves| :: moves[j].from as int == j && moves[j].slots == [] }

  function KindOf(cell: Cell): uint32 { if cell.moves == [] || !Stays(cell.moves) then 2 else if cell.stop.Some? then 1 else 0 }

  function BeforeOf(hasChecks: bool, c: char): Option<char> { if hasChecks then Some(Plain(c)) else None }

  ghost predicate IsCell(cell: Cell, step: Step, shapes: seq<Shape>, before: Option<char>) {
    && |cell.moves| == |step.from| && (forall j | 0 <= j < |cell.moves| :: IsMove(cell.moves[j], step.from[j]))
    && cell.stop.Some? == step.stop.Some? && (cell.stop.Some? ==> IsMove(cell.stop.value, step.stop.value))
    && cell.to as int < |shapes| && (step.states != [] ==> shapes[cell.to] == Shape(step.states, before))
  }

  // Row r, for list r of rests: a cell for each class of characters, and one for the end of the text. `codes` has what the loop needs of all cells: a row
  // begins at r * width, first for each of the characters below 128, then for each class. A code is where the next row begins, times 4, and what to do.
  datatype Table = Table(classes: Classes, width: uint32, hasChecks: bool, codes: seq<uint32>, rows: seq<seq<Cell>>, starts: seq<uint32>, most: uint32, ghost shapes: seq<Shape>) {
    ghost predicate Valid(auto: Auto) {
      && auto.Valid() && hasChecks == HasChecks(auto.rules) && classes.Valid(AllSets(auto.rules))
      && width as int == 128 + |classes.reps| + 1 && 0 < |rows| == |shapes| && |shapes| * width as int < Limit && most < 0x10000 && |codes| == |shapes| * width as int
      && (forall r | 0 <= r < |shapes| :: AreRests(shapes[r].states, |auto.rules|) && |shapes[r].states| <= most as int)
      && (forall r | 0 <= r < |rows| :: |rows[r]| == |classes.reps| + 1)
      && (forall r, k | 0 <= r < |rows| && 0 <= k < |classes.reps| + 1 :: CellIsRight(auto, r, k))
      && (forall r, k {:trigger rows[r][k]} | 0 <= r < |rows| && 0 <= k < |classes.reps| + 1 :: CodeIsRight(r, 128 + k, k))
      && (forall r, c {:trigger rows[r], classes.ascii[c]} | 0 <= r < |rows| && 0 <= c < 128 :: CodeIsRight(r, c, classes.ascii[c] as nat))
      && |starts| == 4 && forall j | 0 <= j < 4 :: starts[j] as int < |shapes| && shapes[starts[j]] == StartShape(hasChecks, j)
    }

    ghost predicate CellIsRight(auto: Auto, r: nat, k: nat)
      requires auto.Valid() && r < |rows| == |shapes| && k < |rows[r]| == |classes.reps| + 1 && AreRests(shapes[r].states, |auto.rules|)
    {
      var next := if k < |classes.reps| then Some(classes.reps[k]) else None;
      && IsCell(rows[r][k], StepOf(auto, shapes[r].states, Around(shapes[r].before, next)), shapes, if next.Some? then BeforeOf(hasChecks, next.value) else None)
    }

    // The code at `place` of row r is that of cell k.
    ghost predicate CodeIsRight(r: nat, place: nat, k: nat)
      requires r < |rows| && place < width as nat && k < |rows[r]| && |codes| == |rows| * width as nat
    {
      InRow(r, place, width as nat, |rows|);
      codes[r * width as nat + place] as int == rows[r][k].to as int * width as int * 4 + KindOf(rows[r][k]) as int
    }
  }

  lemma InRow(r: nat, k: nat, width: nat, rows: nat)
    requires r < rows && k < width
    ensures 0 <= r * width + k < rows * width
  { assert (r + 1) * width <= rows * width; }

  // What can stand before the first character that is tried.
  function StartShape(hasChecks: bool, j: nat): Shape { Shape([0], if !hasChecks || j == 0 then None else Some(if j == 1 then ' ' else if j == 2 then 'a' else '\n')) }

  function StartOf(s: string, i: nat): (j: nat)
    requires i <= |s|
    ensures j < 4
  { if i == 0 then 0 else var c := Plain(s[i - 1]); if c == '\n' then 3 else if c == 'a' then 2 else 1 }

  // ---------------------------------------------------------------- in the text there is what the table was made for

  // What the shape knows about the character before.
  ghost predicate Fits(hasChecks: bool, before: Option<char>, s: string, i: nat)
    requires i <= |s|
  { hasChecks ==> before.Some? == (i > 0) && (i > 0 ==> Plain(before.value) == Plain(s[i - 1])) }

  lemma WordsAreAlike(c: char, d: char, sets: seq<Ranges>)
    requires AreAlike(c, d, sets) && WordRanges in sets && LineRanges in sets
    ensures Plain(c) == Plain(d)
  {
    assert In(WordRanges, c) == In(WordRanges, d) && In(LineRanges, c) == In(LineRanges, d);
    IsWordRange(c); IsWordRange(d); IsLineRange(c); IsLineRange(d);
  }

  lemma IsWordRange(c: char) ensures In(WordRanges, c) == IsWord(c)
  { if IsWord(c) { var k := if c <= '9' then 0 else if c <= 'Z' then 1 else if c == '_' then 2 else 3; assert WordRanges[k].0 <= c <= WordRanges[k].1; } }

  lemma IsLineRange(c: char) ensures In(LineRanges, c) == (c == '\n')
  { if c == '\n' { assert LineRanges[0].0 <= c <= LineRanges[0].1; } }

  lemma SetsAreThere(rules: seq<seq<Rule>>)
    ensures HasChecks(rules) ==> WordRanges in AllSets(rules) && LineRanges in AllSets(rules)
  { assert WordRanges in [WordRanges, LineRanges] && LineRanges in [WordRanges, LineRanges]; }

  // One step of the table is the step in the text. `next`: the character of its class.
  lemma SameStep(auto: Auto, states: seq<nat>, before: Option<char>, next: Option<char>, s: string, i: nat)
    requires auto.Valid() && AreRests(states, |auto.rules|) && i <= |s| && Fits(HasChecks(auto.rules), before, s, i)
    requires next.Some? == (i < |s|) && (next.Some? ==> AreAlike(s[i], next.value, AllSets(auto.rules)))
    ensures StepOf(auto, states, Around(before, next)) == StepOf(auto, states, AroundOf(s, i))
    ensures next.Some? ==> Fits(HasChecks(auto.rules), BeforeOf(HasChecks(auto.rules), next.value), s, i + 1)
  {
    var a, b, sets := Around(before, next), AroundOf(s, i), AllSets(auto.rules);
    SetsAreThere(auto.rules);
    if HasChecks(auto.rules) && next.Some? { WordsAreAlike(s[i], next.value, sets); }
    forall k, j | 0 <= k < |auto.rules| && 0 <= j < |auto.rules[k]| ensures SameFor(auto.rules[k][j], a, b) {
      var rule := auto.rules[k][j];
      if rule.checks != [] {
        assert HasChecks(auto.rules);
        forall c <- rule.checks ensures HoldsIn(c, a) == HoldsIn(c, b) { SameHere(c, a, b); }
      }
      if rule.to >= 0 && next.Some? { assert rule.ranges in sets; }
    }
    SameSteps(auto, states, a, b, 0, Step([], [], None));
  }
}
