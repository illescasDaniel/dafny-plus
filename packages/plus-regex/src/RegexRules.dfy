// What a pattern means, and why it can be tried in linear time.
//
// `Runs` is the meaning: all ways in which a pattern can match from a place on, in the order in which a program that goes back after each mistake
// (Perl, JavaScript, Python) tries them. The first one counts. Such a program can need forever for some patterns. Here `Heads` says for a pattern
// what it can do first, and what is left of it after that. There are few different rests, so they can be numbered, and a text is read once with a
// list of those numbers. `HeadsAreRuns` and `StepIsRight` prove that this finds the same.
module Plus.RegexRules {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Buffers

  // Characters from the first to the second one.
  type Ranges = seq<(char, char)>
  datatype Check = TextStart | TextEnd | LineStart | LineEnd | WordEdge | NoWordEdge

  datatype Node =
    | Nothing
    | OneOf(ranges: Ranges)
    // Made by Both. The key is for finding equal ones fast; it says nothing about what this means.
    | Then(first: Node, second: Node, key: Key := 0)
    | Either(first: Node, second: Node)
    // As often as it goes, or with `isLazy` as rarely. Each time at least one character.
    | Many(node: Node, isLazy: bool)
    // The place where it is now is kept as this number: a group is its content between two marks.
    | Mark(slot: nat)
    | Only(check: Check)

  type Key = k: uint64 | k < 0x8000_0000

  function Mixed(a: Key, b: Key): Key { (a * 1_000_003 + b) % 0x7FFF_FFFF }

  // Equal nodes have the same key, and others hardly ever.
  function KeyOf(node: Node): Key {
    match node
    case Nothing => 1
    case OneOf(ranges) => KeyOfRanges(ranges, 0, 2)
    case Then(_, _, key) => key
    case Either(first, second) => Mixed(Mixed(3, KeyOf(first)), KeyOf(second))
    case Many(inner, isLazy) => Mixed(if isLazy then 4 else 5, KeyOf(inner))
    case Mark(slot) => Mixed(6, (slot % 0x7FFF_FFFF) as uint64)
    case Only(check) => Mixed(7, match check case TextStart => 1 case TextEnd => 2 case LineStart => 3 case LineEnd => 4 case WordEdge => 5 case NoWordEdge => 6)
  }

  function {:tailrecursion} KeyOfRanges(ranges: Ranges, k: nat, done: Key): Key
    requires k <= |ranges|
    decreases |ranges| - k
  { if k == |ranges| then done else KeyOfRanges(ranges, k + 1, Mixed(Mixed(done, ranges[k].0 as uint64), ranges[k].1 as uint64)) }

  function {:tailrecursion} KeyOfAll(nodes: seq<Node>, k: nat := 0, done: Key := 9): Key
    requires k <= |nodes|
    decreases |nodes| - k
  { if k == |nodes| then done else KeyOfAll(nodes, k + 1, Mixed(done, KeyOf(nodes[k]))) }

  // One after the other.
  function Both(first: Node, second: Node): Node { Then(first, second, Mixed(Mixed(8, KeyOf(first)), KeyOf(second))) }

  // Where a match ends, and what was kept on the way; -1 is nowhere.
  type Marks = seq<int>
  datatype Run = Run(end: nat, marks: Marks)

  predicate In(ranges: Ranges, c: char) { exists r <- ranges :: r.0 <= c <= r.1 } by method {
    var count := Size(ranges);
    for k: uint32 := 0 to count
      invariant forall j | 0 <= j < k as int :: !(ranges[j].0 <= c <= ranges[j].1)
    { var r := ranges[k]; if r.0 <= c && c <= r.1 { return true; } }
    return false;
  }

  predicate IsWord(c: char) { 'a' <= c <= 'z' || 'A' <= c <= 'Z' || '0' <= c <= '9' || c == '_' }

  predicate Holds(check: Check, s: string, i: nat)
    requires i <= |s|
  {
    match check
    case TextStart => i == 0
    case TextEnd => i == |s|
    case LineStart => i == 0 || s[i - 1] == '\n'
    case LineEnd => i == |s| || s[i] == '\n'
    case WordEdge => IsEdge(s, i)
    case NoWordEdge => !IsEdge(s, i)
  }

  predicate IsEdge(s: string, i: nat)
    requires i <= |s|
  { (i > 0 && IsWord(s[i - 1])) != (i < |s| && IsWord(s[i])) }

  function Kept(marks: Marks, slot: nat, i: int): Marks { if slot < |marks| then marks[slot := i] else marks }

  // ---------------------------------------------------------------- the meaning

  ghost function Runs(node: Node, s: string, i: nat, marks: Marks): (all: seq<Run>)
    requires i <= |s|
    ensures forall r <- all :: i <= r.end <= |s| && |r.marks| == |marks|
    decreases |s| - i, node, 1, 0
  {
    match node
    case Nothing => [Run(i, marks)]
    case OneOf(ranges) => if i < |s| && In(ranges, s[i]) then [Run(i + 1, marks)] else []
    case Then(first, _, _) => Onward(Runs(first, s, i, marks), node, s, i, marks)
    case Either(first, second) => Runs(first, s, i, marks) + Runs(second, s, i, marks)
    case Many(inner, isLazy) =>
      var more := Onward(Runs(inner, s, i, marks), node, s, i, marks);
      if isLazy then [Run(i, marks)] + more else more + [Run(i, marks)]
    case Mark(slot) => [Run(i, Kept(marks, slot, i))]
    case Only(check) => if Holds(check, s, i) then [Run(i, marks)] else []
  }

  // After each of these, what comes next in `node`: its second part, or once more all of it.
  ghost function Onward(runs: seq<Run>, node: Node, s: string, i: nat, marks: Marks): (all: seq<Run>)
    requires i <= |s| && (node.Then? || node.Many?)
    requires forall r <- runs :: i <= r.end <= |s| && |r.marks| == |marks|
    ensures forall r <- all :: i <= r.end <= |s| && |r.marks| == |marks|
    decreases |s| - i, node, 0, |runs|
  {
    if runs == [] then []
    else
      (if node.Then? then Runs(node.second, s, runs[0].end, runs[0].marks)
       else if runs[0].end > i then Runs(node, s, runs[0].end, runs[0].marks) else [])
      + Onward(runs[1..], node, s, i, marks)
  }

  // One after the other.
  ghost function RunsOf(nodes: seq<Node>, s: string, i: nat, marks: Marks): (all: seq<Run>)
    requires i <= |s|
    ensures forall r <- all :: i <= r.end <= |s| && |r.marks| == |marks|
    decreases |nodes|, 0
  {
    if nodes == [] then [Run(i, marks)] else After(Runs(nodes[0], s, i, marks), nodes[1..], s, i, marks)
  }

  ghost function After(runs: seq<Run>, nodes: seq<Node>, s: string, i: nat, marks: Marks): (all: seq<Run>)
    requires i <= |s| && forall r <- runs :: i <= r.end <= |s| && |r.marks| == |marks|
    ensures forall r <- all :: i <= r.end <= |s| && |r.marks| == |marks|
    decreases |nodes|, 1, |runs|
  {
    if runs == [] then [] else RunsOf(nodes, s, runs[0].end, runs[0].marks) + After(runs[1..], nodes, s, i, marks)
  }

  // ---------------------------------------------------------------- what a pattern can do first

  // When the checks hold here: keep the place in these slots, and it is done, or take a character of these and go on with the rest.
  datatype Head = Done(checks: seq<Check>, slots: seq<nat>) | Eat(checks: seq<Check>, slots: seq<nat>, ranges: Ranges, rest: seq<Node>)

  function Heads(node: Node): seq<Head> {
    match node
    case Nothing => [Done([], [])]
    case OneOf(ranges) => [Eat([], [], ranges, [])]
    case Then(first, second, _) => Followed(Heads(first), Heads(second), [second])
    case Either(first, second) => Heads(first) + Heads(second)
    case Many(inner, isLazy) => var more := Followed(Heads(inner), [], [node]); if isLazy then [Done([], [])] + more else more + [Done([], [])]
    case Mark(slot) => [Done([], [slot])]
    case Only(check) => [Done([check], [])]
  } by method {
    match node
    case Nothing => return [Done([], [])];
    case OneOf(ranges) => return [Eat([], [], ranges, [])];
    case Then(first, second, _) =>
      var a := Heads(first);
      if AllEat(a, 0) { OnlyEats(a, [], Heads(second), [second]); return Followed(a, [], [second]); }
      return Followed(a, Heads(second), [second]);
    case Either(first, second) => return Heads(first) + Heads(second);
    case Many(inner, isLazy) => var more := Followed(Heads(inner), [], [node]); return if isLazy then [Done([], [])] + more else more + [Done([], [])];
    case Mark(slot) => return [Done([], [slot])];
    case Only(check) => return [Done([check], [])];
  }

  function HeadsOf(nodes: seq<Node>): seq<Head> {
    if nodes == [] then [Done([], [])] else Followed(Heads(nodes[0]), HeadsOf(nodes[1..]), nodes[1..])
  } by method {
    if nodes == [] { return [Done([], [])]; }
    var a, rest := Heads(nodes[0]), nodes[1..];
    if AllEat(a, 0) { OnlyEats(a, [], HeadsOf(rest), rest); return Followed(a, [], rest); }
    return Followed(a, HeadsOf(rest), rest);
  }

  predicate {:tailrecursion} AllEat(heads: seq<Head>, k: nat)
    requires k <= |heads|
    ensures AllEat(heads, k) == forall j | k <= j < |heads| :: heads[j].Eat?
    decreases |heads| - k
  { if k == |heads| then true else if heads[k].Done? then false else AllEat(heads, k + 1) }

  // Then what comes after it does not matter yet.
  lemma OnlyEats(heads: seq<Head>, next: seq<Head>, other: seq<Head>, nodes: seq<Node>)
    requires forall h <- heads :: h.Eat?
    ensures Followed(heads, next, nodes) == Followed(heads, other, nodes)
  { if heads != [] { assert heads[0].Eat?; OnlyEats(heads[1..], next, other, nodes); } }

  // `heads`, and then nodes with these heads.
  function Followed(heads: seq<Head>, next: seq<Head>, nodes: seq<Node>): seq<Head> {
    if heads == [] then []
    else
      (match heads[0]
       case Done(checks, slots) => Late(next, checks, slots)
       case Eat(checks, slots, ranges, rest) => [Eat(checks, slots, ranges, rest + nodes)])
      + Followed(heads[1..], next, nodes)
  }

  // The same, with these checks and slots before.
  function Late(heads: seq<Head>, checks: seq<Check>, slots: seq<nat>): seq<Head> {
    if heads == [] then []
    else [if heads[0].Done? then Done(checks + heads[0].checks, slots + heads[0].slots)
          else Eat(checks + heads[0].checks, slots + heads[0].slots, heads[0].ranges, heads[0].rest)] + Late(heads[1..], checks, slots)
  }

  predicate AllHold(checks: seq<Check>, s: string, i: nat)
    requires i <= |s|
  { forall check <- checks :: Holds(check, s, i) }

  function KeptAll(marks: Marks, slots: seq<nat>, i: int): (r: Marks)
    ensures |r| == |marks|
    decreases |slots|
  { if |slots| == 0 then marks else KeptAll(Kept(marks, slots[0], i), slots[1..], i) } by method {
    if |slots| == 0 { return marks; }
    // A few: one after the other. Many: in one copy.
    if |slots| <= 8 { return KeptAll(Kept(marks, slots[0], i), slots[1..], i); }
    var all := new int[|marks|](j requires 0 <= j < |marks| => marks[j]);
    assert all[..] == marks && slots[0..] == slots;
    for k := 0 to |slots|
      invariant KeptAll(all[..], slots[k..], i) == KeptAll(marks, slots, i)
    {
      assert slots[k..][0] == slots[k] && slots[k..][1..] == slots[k + 1..];
      ghost var next := Kept(all[..], slots[k], i);
      if slots[k] < all.Length { all[slots[k]] := i; }
      assert all[..] == next;
    }
    assert slots[|slots|..] == [];
    return all[..];
  }

  ghost function HeadRuns(h: Head, s: string, i: nat, marks: Marks): (all: seq<Run>)
    requires i <= |s|
    ensures forall r <- all :: i <= r.end <= |s| && |r.marks| == |marks|
  {
    if !AllHold(h.checks, s, i) then []
    else
      var kept := KeptAll(marks, h.slots, i);
      if h.Done? then [Run(i, kept)] else if i < |s| && In(h.ranges, s[i]) then RunsOf(h.rest, s, i + 1, kept) else []
  }

  ghost function HeadsRuns(heads: seq<Head>, s: string, i: nat, marks: Marks): (all: seq<Run>)
    requires i <= |s|
    ensures forall r <- all :: i <= r.end <= |s| && |r.marks| == |marks|
  { if heads == [] then [] else HeadRuns(heads[0], s, i, marks) + HeadsRuns(heads[1..], s, i, marks) }

  // ---------------------------------------------------------------- both are the same

  lemma HeadsRunsOfBoth(a: seq<Head>, b: seq<Head>, s: string, i: nat, marks: Marks)
    requires i <= |s|
    ensures HeadsRuns(a + b, s, i, marks) == HeadsRuns(a, s, i, marks) + HeadsRuns(b, s, i, marks)
  {
    if a == [] { assert a + b == b; } else { assert (a + b)[1..] == a[1..] + b; HeadsRunsOfBoth(a[1..], b, s, i, marks); }
  }

  lemma AfterBoth(a: seq<Run>, b: seq<Run>, nodes: seq<Node>, s: string, i: nat, marks: Marks)
    requires i <= |s| && (forall r <- a :: i <= r.end <= |s| && |r.marks| == |marks|) && forall r <- b :: i <= r.end <= |s| && |r.marks| == |marks|
    ensures After(a + b, nodes, s, i, marks) == After(a, nodes, s, i, marks) + After(b, nodes, s, i, marks)
  {
    if a == [] { assert a + b == b; } else { assert (a + b)[1..] == a[1..] + b; AfterBoth(a[1..], b, nodes, s, i, marks); }
  }

  // Where the runs begin does not matter for what comes after them.
  lemma AfterFrom(runs: seq<Run>, nodes: seq<Node>, s: string, i: nat, j: nat, marks: Marks, others: Marks)
    requires i <= |s| && j <= |s| && |marks| == |others|
    requires (forall r <- runs :: i <= r.end <= |s| && |r.marks| == |marks|) && forall r <- runs :: j <= r.end <= |s|
    ensures After(runs, nodes, s, i, marks) == After(runs, nodes, s, j, others)
  { if runs != [] { AfterFrom(runs[1..], nodes, s, i, j, marks, others); } }

  // `more` after what comes after.
  lemma AfterTwice(runs: seq<Run>, nodes: seq<Node>, more: seq<Node>, s: string, i: nat, marks: Marks)
    requires i <= |s| && forall r <- runs :: i <= r.end <= |s| && |r.marks| == |marks|
    ensures After(After(runs, nodes, s, i, marks), more, s, i, marks) == After(runs, nodes + more, s, i, marks)
    decreases |nodes|, 1, |runs|
  {
    if runs != [] {
      var r := runs[0];
      var here, rest := RunsOf(nodes, s, r.end, r.marks), After(runs[1..], nodes, s, i, marks);
      AfterBoth(here, rest, more, s, i, marks);
      RunsOfBoth(nodes, more, s, r.end, r.marks);
      AfterFrom(here, more, s, i, r.end, marks, r.marks);
      AfterTwice(runs[1..], nodes, more, s, i, marks);
    }
  }

  lemma AfterNothing(runs: seq<Run>, s: string, i: nat, marks: Marks)
    requires i <= |s| && forall r <- runs :: i <= r.end <= |s| && |r.marks| == |marks|
    ensures After(runs, [], s, i, marks) == runs
  { if runs != [] { AfterNothing(runs[1..], s, i, marks); } }

  lemma RunsOfBoth(nodes: seq<Node>, more: seq<Node>, s: string, i: nat, marks: Marks)
    requires i <= |s|
    ensures RunsOf(nodes + more, s, i, marks) == After(RunsOf(nodes, s, i, marks), more, s, i, marks)
    decreases |nodes|, 0
  {
    if nodes == [] {
      assert nodes + more == more;
      assert After([Run(i, marks)], more, s, i, marks) == RunsOf(more, s, i, marks) + After([], more, s, i, marks);
    } else {
      assert (nodes + more)[1..] == nodes[1..] + more;
      AfterTwice(Runs(nodes[0], s, i, marks), nodes[1..], more, s, i, marks);
    }
  }

  lemma RunsOfOne(node: Node, s: string, i: nat, marks: Marks)
    requires i <= |s|
    ensures RunsOf([node], s, i, marks) == Runs(node, s, i, marks)
  { assert [node][1..] == []; AfterNothing(Runs(node, s, i, marks), s, i, marks); }

  lemma OnwardIsAfter(runs: seq<Run>, node: Node, s: string, i: nat, marks: Marks)
    requires i <= |s| && node.Then? && forall r <- runs :: i <= r.end <= |s| && |r.marks| == |marks|
    ensures Onward(runs, node, s, i, marks) == After(runs, [node.second], s, i, marks)
  {
    if runs != [] { RunsOfOne(node.second, s, runs[0].end, runs[0].marks); OnwardIsAfter(runs[1..], node, s, i, marks); }
  }

  lemma KeptTwice(marks: Marks, a: seq<nat>, b: seq<nat>, i: int)
    ensures KeptAll(marks, a + b, i) == KeptAll(KeptAll(marks, a, i), b, i)
    decreases |a|
  { if a == [] { assert a + b == b; } else { assert (a + b)[1..] == a[1..] + b; KeptTwice(Kept(marks, a[0], i), a[1..], b, i); } }

  lemma LateRuns(heads: seq<Head>, checks: seq<Check>, slots: seq<nat>, s: string, i: nat, marks: Marks)
    requires i <= |s|
    ensures HeadsRuns(Late(heads, checks, slots), s, i, marks)
         == if AllHold(checks, s, i) then HeadsRuns(heads, s, i, KeptAll(marks, slots, i)) else []
  {
    if heads != [] {
      var h, late := heads[0], Late(heads, checks, slots);
      assert late[1..] == Late(heads[1..], checks, slots);
      KeptTwice(marks, slots, h.slots, i);
      assert AllHold(checks + h.checks, s, i) == (AllHold(checks, s, i) && AllHold(h.checks, s, i)) by {
        if AllHold(checks + h.checks, s, i) { forall c <- checks ensures Holds(c, s, i) { assert c in checks + h.checks; } forall c <- h.checks ensures Holds(c, s, i) { assert c in checks + h.checks; } }
      }
      LateRuns(heads[1..], checks, slots, s, i, marks);
    }
  }

  // Heads that are followed by nodes: the runs of the heads, and after each the nodes.
  lemma FollowedRuns(heads: seq<Head>, nodes: seq<Node>, s: string, i: nat, marks: Marks)
    requires i <= |s|
    requires forall m: Marks :: |m| == |marks| ==> HeadsRuns(HeadsOf(nodes), s, i, m) == RunsOf(nodes, s, i, m)
    ensures HeadsRuns(Followed(heads, HeadsOf(nodes), nodes), s, i, marks) == After(HeadsRuns(heads, s, i, marks), nodes, s, i, marks)
  {
    if heads != [] {
      var h, next := heads[0], HeadsOf(nodes);
      var one := if h.Done? then Late(next, h.checks, h.slots) else [Eat(h.checks, h.slots, h.ranges, h.rest + nodes)];
      HeadsRunsOfBoth(one, Followed(heads[1..], next, nodes), s, i, marks);
      FollowedRuns(heads[1..], nodes, s, i, marks);
      var here := HeadRuns(h, s, i, marks);
      AfterBoth(here, HeadsRuns(heads[1..], s, i, marks), nodes, s, i, marks);
      var kept := KeptAll(marks, h.slots, i);
      if h.Done? {
        LateRuns(next, h.checks, h.slots, s, i, marks);
        if AllHold(h.checks, s, i) {
          assert here == [Run(i, kept)];
          assert After(here, nodes, s, i, marks) == RunsOf(nodes, s, i, kept) + After([], nodes, s, i, marks);
        }
      } else {
        assert HeadsRuns(one, s, i, marks) == HeadRuns(one[0], s, i, marks) + HeadsRuns([], s, i, marks);
        if AllHold(h.checks, s, i) && i < |s| && In(h.ranges, s[i]) {
          RunsOfBoth(h.rest, nodes, s, i + 1, kept);
          AfterFrom(here, nodes, s, i, i + 1, marks, kept);
        }
      }
    }
  }

  // Those heads of `inner` that eat, and then the whole again.
  lemma AgainRuns(heads: seq<Head>, node: Node, s: string, i: nat, marks: Marks)
    requires i <= |s| && node.Many?
    ensures HeadsRuns(Followed(heads, [], [node]), s, i, marks) == Onward(HeadsRuns(heads, s, i, marks), node, s, i, marks)
  {
    if heads != [] {
      var h := heads[0];
      var one := if h.Done? then Late([], h.checks, h.slots) else [Eat(h.checks, h.slots, h.ranges, h.rest + [node])];
      HeadsRunsOfBoth(one, Followed(heads[1..], [], [node]), s, i, marks);
      AgainRuns(heads[1..], node, s, i, marks);
      var here := HeadRuns(h, s, i, marks);
      OnwardBoth(here, HeadsRuns(heads[1..], s, i, marks), node, s, i, marks);
      var kept := KeptAll(marks, h.slots, i);
      if h.Done? {
        assert here == [] || here == [Run(i, kept)];
        assert Onward(here, node, s, i, marks) == [];
      } else {
        assert HeadsRuns(one, s, i, marks) == HeadRuns(one[0], s, i, marks) + HeadsRuns([], s, i, marks);
        if AllHold(h.checks, s, i) && i < |s| && In(h.ranges, s[i]) {
          RunsOfBoth(h.rest, [node], s, i + 1, kept);
          OnwardAgain(here, node, s, i, i + 1, marks, kept);
        }
      }
    }
  }

  lemma OnwardBoth(a: seq<Run>, b: seq<Run>, node: Node, s: string, i: nat, marks: Marks)
    requires i <= |s| && node.Many?
    requires (forall r <- a :: i <= r.end <= |s| && |r.marks| == |marks|) && forall r <- b :: i <= r.end <= |s| && |r.marks| == |marks|
    ensures Onward(a + b, node, s, i, marks) == Onward(a, node, s, i, marks) + Onward(b, node, s, i, marks)
  { if a == [] { assert a + b == b; } else { assert (a + b)[1..] == a[1..] + b; OnwardBoth(a[1..], b, node, s, i, marks); } }

  // Runs that took at least one character.
  lemma OnwardAgain(runs: seq<Run>, node: Node, s: string, i: nat, j: nat, marks: Marks, others: Marks)
    requires i < j <= |s| && node.Many? && |marks| == |others|
    requires (forall r <- runs :: i <= r.end <= |s| && |r.marks| == |marks|) && forall r <- runs :: j <= r.end
    ensures Onward(runs, node, s, i, marks) == After(runs, [node], s, j, others)
  {
    if runs != [] { RunsOfOne(node, s, runs[0].end, runs[0].marks); OnwardAgain(runs[1..], node, s, i, j, marks, others); }
  }

  lemma HeadsAreRuns(node: Node, s: string, i: nat, marks: Marks)
    requires i <= |s|
    ensures HeadsRuns(Heads(node), s, i, marks) == Runs(node, s, i, marks)
    decreases node
  {
    match node
    case Then(first, second, _) =>
      HeadsAreRuns(first, s, i, marks);
      assert HeadsOf([second]) == Heads(second) by { FollowedByNothing(Heads(second)); }
      forall m: Marks | |m| == |marks| ensures HeadsRuns(HeadsOf([second]), s, i, m) == RunsOf([second], s, i, m) { HeadsAreRuns(second, s, i, m); RunsOfOne(second, s, i, m); }
      FollowedRuns(Heads(first), [second], s, i, marks);
      OnwardIsAfter(Runs(first, s, i, marks), node, s, i, marks);
    case Either(first, second) =>
      HeadsAreRuns(first, s, i, marks); HeadsAreRuns(second, s, i, marks);
      HeadsRunsOfBoth(Heads(first), Heads(second), s, i, marks);
    case Many(inner, isLazy) =>
      HeadsAreRuns(inner, s, i, marks);
      var more, end := Followed(Heads(inner), [], [node]), [Done([], [])];
      AgainRuns(Heads(inner), node, s, i, marks);
      assert HeadsRuns(end, s, i, marks) == HeadRuns(end[0], s, i, marks) + HeadsRuns([], s, i, marks);
      HeadsRunsOfBoth(more, end, s, i, marks); HeadsRunsOfBoth(end, more, s, i, marks);
    case Nothing => assert HeadsRuns(Heads(node), s, i, marks) == HeadRuns(Heads(node)[0], s, i, marks) + HeadsRuns([], s, i, marks);
    case OneOf(ranges) => assert HeadsRuns(Heads(node), s, i, marks) == HeadRuns(Heads(node)[0], s, i, marks) + HeadsRuns([], s, i, marks);
    case Mark(slot) =>
      assert HeadsRuns(Heads(node), s, i, marks) == HeadRuns(Heads(node)[0], s, i, marks) + HeadsRuns([], s, i, marks);
      assert KeptAll(marks, [slot], i) == KeptAll(Kept(marks, slot, i), [], i);
    case Only(check) =>
      assert HeadsRuns(Heads(node), s, i, marks) == HeadRuns(Heads(node)[0], s, i, marks) + HeadsRuns([], s, i, marks);
      assert Heads(node)[0].checks[0] == check;
  }

  lemma FollowedByNothing(heads: seq<Head>)
    ensures Followed(heads, HeadsOf([]), []) == heads
  {
    if heads != [] {
      FollowedByNothing(heads[1..]);
      var h := heads[0];
      if h.Done? { assert Late(HeadsOf([]), h.checks, h.slots) == [Done(h.checks + [], h.slots + [])] + Late([], h.checks, h.slots); assert h.checks + [] == h.checks && h.slots + [] == h.slots; }
      else { assert h.rest + [] == h.rest; }
      assert heads == [h] + heads[1..];
    }
  }

  lemma HeadsOfAreRuns(nodes: seq<Node>, s: string, i: nat, marks: Marks)
    requires i <= |s|
    ensures HeadsRuns(HeadsOf(nodes), s, i, marks) == RunsOf(nodes, s, i, marks)
    decreases |nodes|
  {
    if nodes == [] {
      assert HeadsRuns(HeadsOf(nodes), s, i, marks) == HeadRuns(Done([], []), s, i, marks) + HeadsRuns([], s, i, marks);
    } else {
      HeadsAreRuns(nodes[0], s, i, marks);
      forall m: Marks | |m| == |marks| ensures HeadsRuns(HeadsOf(nodes[1..]), s, i, m) == RunsOf(nodes[1..], s, i, m) { HeadsOfAreRuns(nodes[1..], s, i, m); }
      FollowedRuns(Heads(nodes[0]), nodes[1..], s, i, marks);
    }
  }
}
