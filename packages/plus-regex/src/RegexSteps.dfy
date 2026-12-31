// A pattern as numbered rests, and the step from one character to the next. `StepIsRight` is why reading the text once is enough.
module Plus.RegexSteps {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened RegexRules
  import opened Buffers

  // When the checks hold here: keep the place in these slots, and go on with rest `to` after one of these characters. -1: done.
  datatype Rule = Rule(checks: seq<Check>, slots: seq<nat>, ranges: Ranges, to: int)

  // rules[k] is what rests[k] can do first.
  datatype Auto = Auto(rules: seq<seq<Rule>>, ghost rests: seq<seq<Node>>) {
    ghost predicate Valid() {
      && |rules| == |rests| && |rests| > 0
      && forall k | 0 <= k < |rules| :: AreRules(rules[k], HeadsOf(rests[k]))
    }

    ghost predicate AreRules(own: seq<Rule>, heads: seq<Head>) {
      |own| == |heads| && forall j | 0 <= j < |own| :: IsRule(own[j], heads[j])
    }

    ghost predicate IsRule(rule: Rule, h: Head) {
      && rule.checks == h.checks && rule.slots == h.slots
      && if h.Done? then rule.to == -1 else rule.ranges == h.ranges && 0 <= rule.to < |rests| && rests[rule.to] == h.rest
    }
  }

  // Numbers of rests.
  ghost predicate AreRests(states: seq<nat>, count: nat) { forall k | 0 <= k < |states| :: states[k] < count }

  // The characters before and after a place.
  datatype Around = Around(before: Option<char>, next: Option<char>)

  function AroundOf(s: string, i: nat): Around
    requires i <= |s|
  { Around(if i > 0 then Some(s[i - 1]) else None, if i < |s| then Some(s[i]) else None) }

  predicate HoldsIn(check: Check, a: Around) {
    match check
    case TextStart => a.before == None
    case TextEnd => a.next == None
    case LineStart => a.before == None || a.before == Some('\n')
    case LineEnd => a.next == None || a.next == Some('\n')
    case WordEdge => IsEdgeIn(a)
    case NoWordEdge => !IsEdgeIn(a)
  }

  predicate IsEdgeIn(a: Around) { (a.before.Some? && IsWord(a.before.value)) != (a.next.Some? && IsWord(a.next.value)) }

  predicate AllHoldIn(checks: seq<Check>, a: Around) { |checks| == 0 || forall check <- checks :: HoldsIn(check, a) }

  // How many rules a step from here looks at.
  function {:tailrecursion} LooksOf(auto: Auto, states: seq<nat>, k: nat := 0, sum: nat := 1): nat
    requires AreRests(states, |auto.rules|) && k <= |states|
    decreases |states| - k
  { if k == |states| then sum else LooksOf(auto, states, k + 1, sum + 1 + |auto.rules[states[k]]|) }

  // From a list of rests, the more important first, to the next one. The new one at j came from from[j].0 of the old ones, and keeps the place in the
  // slots from[j].1. `stop`: this old one is done here, and what comes after it no longer counts.
  datatype Step = Step(states: seq<nat>, from: seq<(nat, seq<nat>)>, stop: Option<(nat, seq<nat>)>)

  function StepOf(auto: Auto, states: seq<nat>, a: Around): (r: Step)
    requires auto.Valid() && AreRests(states, |auto.rules|)
    ensures IsStep(r, |auto.rules|, |states|)
  { Steps(auto, states, a, 0, Step([], [], None)) } by method {
    if |states| < 6 && LooksOf(auto, states) < 10 { return Steps(auto, states, a, 0, Step([], [], None)); }
    // Which rests are in the new list, so that nobody has to look for them there.
    var size := Size(auto.rules);
    var isIn := NoneIn(size);
    var to := new Buffer<nat>(16);
    var from := new Buffer<(nat, seq<nat>)>(16);
    ghost var all := Steps(auto, states, a, 0, Step([], [], None));
    var count := Size(states);
    for t: uint32 := 0 to count
      invariant to.Valid() && from.Valid() && fresh(to.Own()) && fresh(from.Own()) && to.Own() !! from.Own() && isIn !in to.Own() + from.Own() && fresh(isIn)
      invariant IsStep(Step(to.all, from.all, None), |auto.rules|, |states|) && AreIn(isIn[..], to.all)
      invariant Steps(auto, states, a, t as nat, Step(to.all, from.all, None)) == all
    {
      var rules := auto.rules[states[t]];
      var size := Size(rules);
      for j: uint32 := 0 to size
        invariant to.Valid() && from.Valid() && fresh(to.Own()) && fresh(from.Own()) && to.Own() !! from.Own() && isIn !in to.Own() + from.Own() && fresh(isIn)
        invariant IsStep(Step(to.all, from.all, None), |auto.rules|, |states|) && AreIn(isIn[..], to.all)
        invariant Steps(auto, states, a, t as nat + 1, StepRules(auto, states, a, t as nat, j as nat, Step(to.all, from.all, None))) == all
      {
        var rule := rules[j];
        assert auto.AreRules(rules, HeadsOf(auto.rests[states[t]]));
        if |rule.checks| == 0 || AllHoldIn(rule.checks, a) {
          if rule.to < 0 {
            var states_ := to.Contents();
            var from_ := from.Contents();
            return Step(states_, from_, Some((t as nat, rule.slots)));
          }
          if a.next.Some? && !isIn[rule.to] && In(rule.ranges, a.next.value) {
            to.Put(rule.to);
            from.Put((t as nat, rule.slots));
            isIn[rule.to] := true;
          }
        }
      }
    }
    var states_ := to.Contents();
    var from_ := from.Contents();
    return Step(states_, from_, None);
  }

  method NoneIn(n: uint32) returns (isIn: array<bool>)
    ensures fresh(isIn) && isIn.Length == n as int && forall k | 0 <= k < n as int :: !isIn[k]
  {
    isIn := new bool[n];
    for k: uint32 := 0 to n invariant forall j | 0 <= j < k as int :: !isIn[j] { isIn[k] := false; }
  }

  ghost predicate AreIn(isIn: seq<bool>, states: seq<nat>) { forall k | 0 <= k < |isIn| :: isIn[k] == (k in states) }

  ghost predicate IsStep(r: Step, rests: nat, olds: nat) {
    && |r.states| == |r.from| && AreRests(r.states, rests) && (forall j | 0 <= j < |r.from| :: r.from[j].0 < olds)
    && (r.stop.Some? ==> r.stop.value.0 < olds)
  }

  function Steps(auto: Auto, states: seq<nat>, a: Around, t: nat, done: Step): (r: Step)
    requires auto.Valid() && t <= |states| && AreRests(states, |auto.rules|) && IsStep(done, |auto.rules|, |states|)
    ensures IsStep(r, |auto.rules|, |states|)
    decreases |states| - t
  {
    if t == |states| || done.stop.Some? then done else Steps(auto, states, a, t + 1, StepRules(auto, states, a, t, 0, done))
  }

  function StepRules(auto: Auto, states: seq<nat>, a: Around, t: nat, j: nat, done: Step): (r: Step)
    requires auto.Valid() && t < |states| && AreRests(states, |auto.rules|) && IsStep(done, |auto.rules|, |states|)
    requires j <= |auto.rules[states[t]]| && done.stop.None?
    ensures IsStep(r, |auto.rules|, |states|)
    decreases |auto.rules[states[t]]| - j
  {
    if j == |auto.rules[states[t]]| then done
    else
      var rule := auto.rules[states[t]][j];
      assert auto.AreRules(auto.rules[states[t]], HeadsOf(auto.rests[states[t]]));
      if !AllHoldIn(rule.checks, a) then StepRules(auto, states, a, t, j + 1, done)
      else if rule.to < 0 then done.(stop := Some((t, rule.slots)))
      else if a.next.None? || !In(rule.ranges, a.next.value) || rule.to in done.states then StepRules(auto, states, a, t, j + 1, done)
      else StepRules(auto, states, a, t, j + 1, done.(states := done.states + [rule.to], from := done.from + [(t, rule.slots)]))
  }

  // ---------------------------------------------------------------- what a list of rests means

  ghost predicate AreMarks(marks: seq<Marks>, states: seq<nat>, size: nat) { |marks| == |states| && forall m <- marks :: |m| == size }

  // All that is still possible, the more important first.
  ghost function Flat(auto: Auto, states: seq<nat>, marks: seq<Marks>, s: string, i: nat): (all: seq<Run>)
    requires auto.Valid() && i <= |s| && |marks| == |states| && AreRests(states, |auto.rules|)
    ensures forall r <- all :: i <= r.end <= |s|
    decreases |states|
  {
    if states == [] then [] else RunsOf(auto.rests[states[0]], s, i, marks[0]) + Flat(auto, states[1..], marks[1..], s, i)
  }

  ghost function First(runs: seq<Run>): Option<Run> { if runs == [] then None else Some(runs[0]) }

  // The marks of the new ones.
  function NewMarks(marks: seq<Marks>, from: seq<(nat, seq<nat>)>, i: nat): (r: seq<Marks>)
    requires forall j | 0 <= j < |from| :: from[j].0 < |marks|
    ensures |r| == |from| && forall j | 0 <= j < |r| :: r[j] == KeptAll(marks[from[j].0], from[j].1, i)
  { seq(|from|, j requires 0 <= j < |from| => KeptAll(marks[from[j].0], from[j].1, i)) } by method {
    var n := Size(from);
    var all := new Marks[n];
    for j: uint32 := 0 to n
      invariant forall k | 0 <= k < j as int :: all[k] == KeptAll(marks[from[k].0], from[k].1, i)
    { var f := from[j]; all[j] := if |f.1| == 0 then marks[f.0] else KeptAll(marks[f.0], f.1, i); }
    return all[..];
  }

  ghost function StopRuns(marks: seq<Marks>, stop: Option<(nat, seq<nat>)>, i: nat): seq<Run>
    requires stop.Some? ==> stop.value.0 < |marks|
  { if stop.None? then [] else [Run(i, KeptAll(marks[stop.value.0], stop.value.1, i))] }

  // What the new list means, at the next place. At the end of the text there is none.
  ghost function Later(auto: Auto, r: Step, marks: seq<Marks>, s: string, i: nat): seq<Run>
    requires auto.Valid() && i <= |s| && IsStep(r, |auto.rules|, |marks|)
  {
    (if i == |s| then [] else Flat(auto, r.states, NewMarks(marks, r.from, i), s, i + 1)) + StopRuns(marks, r.stop, i)
  }

  // ---------------------------------------------------------------- marks do not change what is possible

  // The same ends in the same order.
  ghost predicate SameEnds(a: seq<Run>, b: seq<Run>) { |a| == |b| && forall k | 0 <= k < |a| :: a[k].end == b[k].end }

  lemma SameRuns(node: Node, s: string, i: nat, m: Marks, n: Marks)
    requires i <= |s|
    ensures SameEnds(Runs(node, s, i, m), Runs(node, s, i, n))
    decreases |s| - i, node, 1, 0
  {
    match node
    case Then(first, _, _) => SameRuns(first, s, i, m, n); SameOnward(Runs(first, s, i, m), Runs(first, s, i, n), node, s, i, m, n);
    case Either(first, second) => SameRuns(first, s, i, m, n); SameRuns(second, s, i, m, n);
    case Many(inner, _) => SameRuns(inner, s, i, m, n); SameOnward(Runs(inner, s, i, m), Runs(inner, s, i, n), node, s, i, m, n);
    case _ =>
  }

  lemma SameOnward(a: seq<Run>, b: seq<Run>, node: Node, s: string, i: nat, m: Marks, n: Marks)
    requires i <= |s| && (node.Then? || node.Many?) && SameEnds(a, b)
    requires (forall r <- a :: i <= r.end <= |s| && |r.marks| == |m|) && forall r <- b :: i <= r.end <= |s| && |r.marks| == |n|
    ensures SameEnds(Onward(a, node, s, i, m), Onward(b, node, s, i, n))
    decreases |s| - i, node, 0, |a|
  {
    if a != [] {
      if node.Then? { SameRuns(node.second, s, a[0].end, a[0].marks, b[0].marks); }
      else if a[0].end > i { SameRuns(node, s, a[0].end, a[0].marks, b[0].marks); }
      SameOnward(a[1..], b[1..], node, s, i, m, n);
    }
  }

  lemma SameRunsOf(nodes: seq<Node>, s: string, i: nat, m: Marks, n: Marks)
    requires i <= |s|
    ensures SameEnds(RunsOf(nodes, s, i, m), RunsOf(nodes, s, i, n))
    decreases |nodes|, 0
  { if nodes != [] { SameRuns(nodes[0], s, i, m, n); SameAfter(Runs(nodes[0], s, i, m), Runs(nodes[0], s, i, n), nodes[1..], s, i, m, n); } }

  lemma SameAfter(a: seq<Run>, b: seq<Run>, nodes: seq<Node>, s: string, i: nat, m: Marks, n: Marks)
    requires i <= |s| && SameEnds(a, b)
    requires (forall r <- a :: i <= r.end <= |s| && |r.marks| == |m|) && forall r <- b :: i <= r.end <= |s| && |r.marks| == |n|
    ensures SameEnds(After(a, nodes, s, i, m), After(b, nodes, s, i, n))
    decreases |nodes|, 1, |a|
  { if a != [] { SameRunsOf(nodes, s, a[0].end, a[0].marks, b[0].marks); SameAfter(a[1..], b[1..], nodes, s, i, m, n); } }

  // ---------------------------------------------------------------- lists of rests

  lemma FlatOfBoth(auto: Auto, a: seq<nat>, b: seq<nat>, ma: seq<Marks>, mb: seq<Marks>, s: string, i: nat)
    requires auto.Valid() && i <= |s| && |ma| == |a| && |mb| == |b| && AreRests(a, |auto.rules|) && AreRests(b, |auto.rules|)
    ensures AreRests(a + b, |auto.rules|) && Flat(auto, a + b, ma + mb, s, i) == Flat(auto, a, ma, s, i) + Flat(auto, b, mb, s, i)
    decreases |a|
  {
    if a == [] { assert a + b == b && ma + mb == mb; }
    else { assert (a + b)[1..] == a[1..] + b && (ma + mb)[1..] == ma[1..] + mb; FlatOfBoth(auto, a[1..], b, ma[1..], mb, s, i); }
  }

  // Where one of them can go on, all of them can.
  lemma FlatHasOne(auto: Auto, states: seq<nat>, marks: seq<Marks>, s: string, i: nat, k: nat, m: Marks)
    requires auto.Valid() && i <= |s| && AreMarks(marks, states, |m|) && AreRests(states, |auto.rules|) && k in states
    ensures RunsOf(auto.rests[k], s, i, m) != [] ==> Flat(auto, states, marks, s, i) != []
    decreases |states|
  {
    if states[0] == k { SameRunsOf(auto.rests[k], s, i, m, marks[0]); }
    else { assert k in states[1..]; FlatHasOne(auto, states[1..], marks[1..], s, i, k, m); }
  }

  lemma AroundIsRight(check: Check, s: string, i: nat)
    requires i <= |s|
    ensures HoldsIn(check, AroundOf(s, i)) == Holds(check, s, i)
  {}

  lemma AllAroundIsRight(checks: seq<Check>, s: string, i: nat)
    requires i <= |s|
    ensures AllHoldIn(checks, AroundOf(s, i)) == AllHold(checks, s, i)
  {
    if AllHold(checks, s, i) { forall c <- checks ensures HoldsIn(c, AroundOf(s, i)) { AroundIsRight(c, s, i); } }
    if AllHoldIn(checks, AroundOf(s, i)) { forall c <- checks ensures Holds(c, s, i) { AroundIsRight(c, s, i); } }
  }

  // What is in front of more is the first, whatever comes later.
  lemma FirstInFront(a: seq<Run>, b: seq<Run>, c: seq<Run>, more: seq<Run>)
    requires b == [] ==> a == []
    ensures First(b + (a + c) + more) == First(b + c + more)
  { if b == [] { assert a + c == c; } }

  lemma InFront(a: seq<Run>, b: seq<Run>, c: seq<Run>, more: seq<Run>)
    ensures b + (a + c) + more == b + a + c + more
  {}

  // What was done so far, and then what is left: the first of it stays the same.
  lemma {:isolate_assertions} RulesAreRight(auto: Auto, states: seq<nat>, marks: seq<Marks>, s: string, i: nat, t: nat, j: nat, done: Step, more: seq<Run>, size: nat)
    requires auto.Valid() && i <= |s| && t < |states| && AreRests(states, |auto.rules|) && AreMarks(marks, states, size)
    requires IsStep(done, |auto.rules|, |states|) && done.stop.None? && j <= |auto.rules[states[t]]|
    ensures var r := StepRules(auto, states, AroundOf(s, i), t, j, done);
      First(Later(auto, r, marks, s, i) + if r.stop.Some? then [] else more)
      == First(Later(auto, done, marks, s, i) + HeadsRuns(HeadsOf(auto.rests[states[t]])[j..], s, i, marks[t]) + more)
    decreases |auto.rules[states[t]]| - j
  {
    var heads := HeadsOf(auto.rests[states[t]]);
    var rules := auto.rules[states[t]];
    assert auto.AreRules(rules, heads);
    var before := Later(auto, done, marks, s, i);
    if j == |rules| {
      assert heads[j..] == [];
      assert before + [] == before;
    } else {
      var rule, h, a := rules[j], heads[j], AroundOf(s, i);
      assert auto.IsRule(rule, h);
      var here, rest := HeadRuns(h, s, i, marks[t]), HeadsRuns(heads[j + 1..], s, i, marks[t]);
      assert HeadsRuns(heads[j..], s, i, marks[t]) == here + rest by { assert heads[j..][0] == h && heads[j..][1..] == heads[j + 1..]; }
      AllAroundIsRight(rule.checks, s, i);
      if !AllHoldIn(rule.checks, a) {
        RulesAreRight(auto, states, marks, s, i, t, j + 1, done, more, size);
        assert here + rest == rest;
      } else if rule.to < 0 {
        var r := done.(stop := Some((t, rule.slots)));
        assert here == [Run(i, KeptAll(marks[t], rule.slots, i))];
        assert Later(auto, r, marks, s, i) == before + here;
        InFront(here, before, rest, more);
        assert First(before + here + rest + more) == First(before + here + []);
      } else if a.next.None? || !In(rule.ranges, a.next.value) {
        RulesAreRight(auto, states, marks, s, i, t, j + 1, done, more, size);
        assert here + rest == rest;
      } else {
        var kept := KeptAll(marks[t], rule.slots, i);
        assert here == RunsOf(auto.rests[rule.to], s, i + 1, kept);
        var fresher := NewMarks(marks, done.from, i);
        if rule.to in done.states {
          RulesAreRight(auto, states, marks, s, i, t, j + 1, done, more, size);
          FlatHasOne(auto, done.states, fresher, s, i + 1, rule.to, kept);
          assert before + [] == before && StopRuns(marks, done.stop, i) == [];
          FirstInFront(here, before, rest, more);
        } else {
          var next := done.(states := done.states + [rule.to], from := done.from + [(t, rule.slots)]);
          RulesAreRight(auto, states, marks, s, i, t, j + 1, next, more, size);
          OneMoreState(auto, done, marks, s, i, t, rule.slots, rule.to);
          InFront(here, before, rest, more);
        }
      }
    }
  }

  lemma OneMoreMark(marks: seq<Marks>, from: seq<(nat, seq<nat>)>, t: nat, slots: seq<nat>, i: nat)
    requires t < |marks| && forall f <- from :: f.0 < |marks|
    ensures NewMarks(marks, from + [(t, slots)], i) == NewMarks(marks, from, i) + [KeptAll(marks[t], slots, i)]
  {}

  lemma OneMoreState(auto: Auto, done: Step, marks: seq<Marks>, s: string, i: nat, t: nat, slots: seq<nat>, to: nat)
    requires auto.Valid() && i < |s| && t < |marks| && to < |auto.rules| && done.stop.None?
    requires var next := done.(states := done.states + [to], from := done.from + [(t, slots)]);
      IsStep(done, |auto.rules|, |marks|) && IsStep(next, |auto.rules|, |marks|)
    ensures var next := done.(states := done.states + [to], from := done.from + [(t, slots)]);
      Later(auto, next, marks, s, i) == Later(auto, done, marks, s, i) + RunsOf(auto.rests[to], s, i + 1, KeptAll(marks[t], slots, i))
  {
    var kept := KeptAll(marks[t], slots, i);
    var fresher := NewMarks(marks, done.from, i);
    OneMoreMark(marks, done.from, t, slots, i);
    FlatOfBoth(auto, done.states, [to], fresher, [kept], s, i + 1);
    var here := RunsOf(auto.rests[to], s, i + 1, kept);
    calc {
      Flat(auto, [to], [kept], s, i + 1);
      here + Flat(auto, [], [], s, i + 1);
      here;
    }
  }

  lemma TwoMore(before: seq<Run>, here: seq<Run>, more: seq<Run>)
    ensures before + (here + more) == before + here + more
  {}

  lemma FlatOfOne(auto: Auto, states: seq<nat>, marks: seq<Marks>, s: string, i: nat, t: nat)
    requires auto.Valid() && i <= |s| && t < |states| && AreRests(states, |auto.rules|) && |marks| == |states|
    ensures AreRests(states[t..], |auto.rules|) && AreRests(states[t + 1..], |auto.rules|)
    ensures Flat(auto, states[t..], marks[t..], s, i)
         == RunsOf(auto.rests[states[t]], s, i, marks[t]) + Flat(auto, states[t + 1..], marks[t + 1..], s, i)
  {
    assert states[t..][0] == states[t] && states[t..][1..] == states[t + 1..] && marks[t..][0] == marks[t] && marks[t..][1..] == marks[t + 1..];
  }

  lemma {:isolate_assertions} StepsAreRight(auto: Auto, states: seq<nat>, marks: seq<Marks>, s: string, i: nat, t: nat, done: Step, size: nat)
    requires auto.Valid() && i <= |s| && t <= |states| && AreRests(states, |auto.rules|) && AreMarks(marks, states, size)
    requires IsStep(done, |auto.rules|, |states|)
    ensures First(Later(auto, Steps(auto, states, AroundOf(s, i), t, done), marks, s, i))
         == First(Later(auto, done, marks, s, i) + if done.stop.Some? then [] else Flat(auto, states[t..], marks[t..], s, i))
    decreases |states| - t
  {
    var before := Later(auto, done, marks, s, i);
    if t == |states| || done.stop.Some? {
      assert before + [] == before;
      if t == |states| { assert states[t..] == []; }
    } else {
      var next := StepRules(auto, states, AroundOf(s, i), t, 0, done);
      FlatOfOne(auto, states, marks, s, i, t);
      var more := Flat(auto, states[t + 1..], marks[t + 1..], s, i);
      var here := RunsOf(auto.rests[states[t]], s, i, marks[t]);
      RulesAreRight(auto, states, marks, s, i, t, 0, done, more, size);
      var heads := HeadsOf(auto.rests[states[t]]);
      assert heads[0..] == heads;
      HeadsOfAreRuns(auto.rests[states[t]], s, i, marks[t]);
      TwoMore(before, here, more);
      StepsAreRight(auto, states, marks, s, i, t + 1, next, size);
    }
  }

  // The first match is still the first one after a step.
  lemma StepIsRight(auto: Auto, states: seq<nat>, marks: seq<Marks>, s: string, i: nat, size: nat)
    requires auto.Valid() && i <= |s| && AreRests(states, |auto.rules|) && AreMarks(marks, states, size)
    ensures First(Later(auto, StepOf(auto, states, AroundOf(s, i)), marks, s, i)) == First(Flat(auto, states, marks, s, i))
  {
    var none := Step([], [], None);
    StepsAreRight(auto, states, marks, s, i, 0, none, size);
    assert states[0..] == states && marks[0..] == marks;
    assert Later(auto, none, marks, s, i) == [];
    assert [] + Flat(auto, states, marks, s, i) == Flat(auto, states, marks, s, i);
  }

  // ---------------------------------------------------------------- the first match in a text

  // From the first place on where there is one: the first one there.
  ghost function FirstFrom(nodes: seq<Node>, s: string, i: nat, marks: Marks): Option<Run>
    requires i <= |s|
    decreases |s| - i
  {
    var here := RunsOf(nodes, s, i, marks);
    if here != [] then Some(here[0]) else if i < |s| then FirstFrom(nodes, s, i + 1, marks) else None
  }
}
