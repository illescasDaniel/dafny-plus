// The normal forms NFD and NFC (Unicode Standard Annex #15): their definitions, the loops that calculate them, and what is proved about them.
// Plus.Unicode has the functions for programs.
module Plus.UnicodeForms {
  import opened Std.BoundedInts
  import opened Buffers
  import opened UnicodeTables
  import opened UnicodeRules
  import opened UnicodeFacts

  // ---------------------------------------------------------------- single characters

  // The combining class: 0 for letters and all else that is no mark. Marks with the same class stay in their order, others are sorted by it.
  opaque function ClassOf(c: char): uint8 { if c < '\U{300}' then 0 else Class(c as uint32) }

  // It starts anew, whatever is before it, and stays as it is in NFC.
  opaque predicate Steady(c: char) { c < '\U{300}' || IsSteady(c as uint32) }

  // It has no parts.
  opaque predicate Whole(c: char) { c < '\U{C0}' || FirstOf(c as uint32) == 0 }

  // All parts of a character: 'ṩ' is 's' with two marks. [c] when it has none.
  opaque function Decomposed(c: char): (parts: string)
    ensures |parts| > 0
    decreases Rank(c as uint32)
  {
    var a, b := FirstOf(c as uint32), SecondOf(c as uint32);
    if a == 0 then [c]
    else
      AllHold(c as uint32);
      if b == 0 then Decomposed(a as char) else Decomposed(a as char) + [b as char]
  }

  // The character that two become, '\0' when they stay two.
  opaque function Both(a: char, b: char): char {
    AllJoin(a as uint32, b as uint32);
    Composite(a as uint32, b as uint32) as char
  }

  // c has no class, no parts, and is no part of a smaller thing: 'a', '字'.
  lemma WholeIsItself(c: char)
    requires Whole(c)
    ensures Decomposed(c) == [c]
  { reveal Whole(), Decomposed(); LatinIsPlain(c as uint32); }

  lemma LatinIsWhole(c: char)
    requires c < '\U{C0}'
    ensures Decomposed(c) == [c]
  { reveal Whole(); WholeIsItself(c); }

  lemma PartsAreWhole(c: char)
    ensures forall d | d in Decomposed(c) :: Whole(d)
    decreases Rank(c as uint32)
  {
    reveal Decomposed(), Whole();
    AllHold(c as uint32);
    if FirstOf(c as uint32) != 0 { PartsAreWhole(FirstOf(c as uint32) as char); }
  }

  // What two become has the parts of both.
  lemma BothIsBoth(a: char, b: char)
    requires Both(a, b) != '\0'
    ensures Decomposed(Both(a, b)) == Decomposed(a) + [b] && !Steady(b)
  {
    reveal Both(), Decomposed(), Steady();
    AllJoin(a as uint32, b as uint32);
    LatinIsPlain(b as uint32);
  }

  // ---------------------------------------------------------------- NFD

  function Decompose(s: string): string {
    if |s| == 0 then "" else Decompose(s[..|s| - 1]) + Decomposed(s[|s| - 1])
  } by method {
    hide Decompose;
    var n := Size(s);
    var i: uint32 := 0;
    assert Decompose(s[..0]) == "" by { reveal Decompose; }
    while i < n && Whole(s[i])
      invariant i <= n && Decompose(s[..i]) == s[..i]
    {
      WholeIsItself(s[i]);
      OneMore(s, 0, i as nat);
      DecomposeLast(s[..i], s[i]);
      i := i + 1;
    }
    assert s[..n] == s;
    if i == n { return s; }
    var all := DecomposeFrom(s, i, n);
    return all;
  }

  // s[..from] has no parts.
  method DecomposeFrom(s: string, from: uint32, n: uint32) returns (all: string)
    requires from as int <= n as int == |s| <= Most && Decompose(s[..from]) == s[..from]
    ensures all == Decompose(s)
  {
    hide Decompose;
    var out := new Buffer<char>(32);
    out.PutPart(s, 0, from);
    assert s[0..from] == s[..from];
    for i: uint32 := from to n
      invariant out.Valid() && fresh(out.Own()) && out.all == Decompose(s[..i])
    {
      PutDecomposed(out, s[i]);
      OneMore(s, 0, i as nat);
      DecomposeLast(s[..i], s[i]);
    }
    assert s[..n] == s;
    all := out.Contents();
  }

  method PutDecomposed(out: Buffer<char>, c: char)
    requires out.Valid()
    modifies out.Own()
    ensures out.Valid() && fresh(out.Own() - old(out.Own())) && out.all == old(out.all) + Decomposed(c)
  {
    if c < '\U{C0}' { LatinIsWhole(c); out.Put(c); } else { PutParts(out, c); }
  }

  method PutParts(out: Buffer<char>, c: char)
    requires out.Valid()
    modifies out.Own()
    ensures out.Valid() && fresh(out.Own() - old(out.Own())) && out.all == old(out.all) + Decomposed(c)
    decreases Rank(c as uint32)
  {
    reveal Decomposed();
    var a := FirstOf(c as uint32);
    if a == 0 { out.Put(c); return; }
    AllHold(c as uint32);
    PutParts(out, a as char);
    var b := SecondOf(c as uint32);
    if b != 0 { out.Put(b as char); }
  }

  // b may be behind a.
  predicate Stays(a: char, b: char) { var k := ClassOf(b); k == 0 || ClassOf(a) <= k }

  ghost predicate IsOrdered(s: string) { forall i | 0 < i < |s| :: Stays(s[i - 1], s[i]) }

  lemma OrderedStays(s: string)
    requires IsOrdered(s)
    ensures Ordered(s) == s
  {
    if |s| > 0 {
      var before := s[..|s| - 1];
      assert forall i | 0 < i < |before| :: Stays(s[i - 1], s[i]) ==> Stays(before[i - 1], before[i]);
      OrderedStays(before);
      if |s| > 1 { assert Stays(s[|s| - 2], s[|s| - 1]); }
    }
  }

  // c at its place, from the end: before all marks with a higher class.
  function Insert(s: string, c: char): string {
    if |s| == 0 || Stays(s[|s| - 1], c) then s + [c] else Insert(s[..|s| - 1], c) + [s[|s| - 1]]
  }

  // The marks behind each letter sorted by their class (Canonical Ordering Algorithm).
  function Ordered(s: string): string {
    if |s| == 0 then "" else Insert(Ordered(s[..|s| - 1]), s[|s| - 1])
  } by method {
    hide Ordered, Insert;
    var n := Size(s);
    if n == 0 { OrderedStays(s); return s; }
    var i: uint32 := 1;
    while i < n && Stays(s[i - 1], s[i])
      invariant 1 <= i <= n && IsOrdered(s[..i])
    { i := i + 1; }
    assert s[..n] == s;
    OrderedStays(s[..i]);
    if i == n { return s; }
    var isLong := HasLongRun(s, i, n);
    if isLong { var all := OrderedByRuns(s, n); return all; }
    var a := new char[n];
    for k: uint32 := 0 to i
      invariant a[..k] == s[..k]
    { a[k] := s[k]; }
    while i < n
      invariant i <= n && a[..i] == Ordered(s[..i])
    {
      OneMore(s, 0, i as nat);
      OrderedLast(s[..i], s[i]);
      InsertInto(a, i, s[i]);
      i := i + 1;
    }
    return a[..n];
  }

  method InsertInto(a: array<char>, count: uint32, c: char)
    requires count as int < a.Length <= Most
    modifies a
    ensures a[..count + 1] == Insert(old(a[..count]), c)
  {
    var j := count;
    ghost var before := a[..count];
    while j > 0 && !Stays(a[j - 1], c)
      invariant j <= count && a[..j] == before[..j] && a[j + 1..count + 1] == before[j..]
      invariant Insert(before, c) == Insert(before[..j], c) + before[j..]
    {
      assert a[j - 1] == before[..j][j - 1];
      a[j] := a[j - 1];
      assert before[..j][..j - 1] == before[..j - 1];
      assert [before[j - 1]] + before[j..] == before[j - 1..];
      j := j - 1;
      assert a[j + 1..count + 1] == [a[j + 1]] + a[j + 2..count + 1];
    }
    a[j] := c;
    assert a[..count + 1] == a[..j] + [c] + a[j + 1..count + 1];
  }

  // ---------------------------------------------------------------- many marks behind one letter

  // To put each mark at its place takes the square of their number. So no text, whoever wrote it, can take long, more than LongRun of them are sorted in
  // another way: first all of the lowest class, then those of the next one.
  const LongRun: uint32 := 64

  method HasLongRun(s: string, from: uint32, n: uint32) returns (isLong: bool)
    requires from as int <= n as int == |s| <= Most
  {
    var run: uint32 := 0;
    for i: uint32 := from to n
      invariant run <= LongRun
    {
      if ClassOf(s[i]) == 0 { run := 0; }
      else if run == LongRun { return true; }
      else { run := run + 1; }
    }
    return false;
  }

  method OrderedByRuns(s: string, n: uint32) returns (all: string)
    requires n as int == |s| <= Most
    ensures all == Ordered(s)
  {
    hide Ordered, Insert;
    var out := new Buffer<char>(256);
    var i: uint32 := 0;
    OrderedStays(s[..0]);
    while i < n
      invariant i <= n && out.Valid() && fresh(out.Own()) && out.all == Ordered(s[..i])
      invariant i == 0 || i == n || ClassOf(s[i]) == 0 || ClassOf(s[i - 1]) == 0
    {
      if ClassOf(s[i]) == 0 {
        out.Put(s[i]);
        OneMore(s, 0, i as nat);
        LetterStays(s[..i], s[i]);
        i := i + 1;
      } else {
        var end := i + 1;
        while end < n && ClassOf(s[end]) != 0
          invariant i < end <= n && forall k | i <= k < end :: ClassOf(s[k]) != 0
        { end := end + 1; }
        PutRun(out, s, i, end);
        OrderedSplit(s[..i], s[i..end]);
        assert s[..end] == s[..i] + s[i..end];
        i := end;
      }
    }
    assert s[..n] == s;
    all := out.Contents();
  }

  method PutRun(out: Buffer<char>, s: string, from: uint32, to: uint32)
    requires out.Valid() && from as int <= to as int <= |s| <= Most
    requires forall k | from <= k < to :: ClassOf(s[k]) != 0
    modifies out.Own()
    ensures out.Valid() && fresh(out.Own() - old(out.Own())) && out.all == old(out.all) + Ordered(s[from..to])
  {
    hide Ordered, OfClass;
    ghost var before, run := out.all, s[from..to];
    for k: uint32 := 1 to 256
      invariant out.Valid() && fresh(out.Own() - old(out.Own())) && out.all == before + UpTo(run, k as nat - 1)
    {
      ghost var lower := out.all;
      assert OfClass(s[from..from], k as nat) == "" by { reveal OfClass; }
      for i: uint32 := from to to
        invariant out.Valid() && fresh(out.Own() - old(out.Own())) && out.all == lower + OfClass(s[from..i], k as nat)
      {
        OfClassLast(s[from..i], s[i], k as nat);
        OneMore(s, from as nat, i as nat);
        if ClassOf(s[i]) as uint32 == k { out.Put(s[i]); }
      }
      assert lower + OfClass(run, k as nat) == before + UpTo(run, k as nat);
    }
    UpToIsOrdered(run, 255);
  }

  ghost function OfClass(s: string, k: nat): string {
    if |s| == 0 then "" else OfClass(s[..|s| - 1], k) + (if ClassOf(s[|s| - 1]) as nat == k then [s[|s| - 1]] else "")
  }

  // Those of class 1, then those of class 2, and so on.
  ghost function UpTo(s: string, k: nat): string { if k == 0 then "" else UpTo(s, k - 1) + OfClass(s, k) }

  lemma OfClassLast(s: string, c: char, k: nat)
    ensures OfClass(s + [c], k) == OfClass(s, k) + (if ClassOf(c) as nat == k then [c] else "")
  { assert (s + [c])[..|s|] == s; }

  lemma OfClassHas(s: string, k: nat)
    ensures forall d | d in OfClass(s, k) :: ClassOf(d) as nat == k
  { if |s| > 0 { OfClassHas(s[..|s| - 1], k); } }

  lemma UpToHas(s: string, k: nat)
    ensures forall d | d in UpTo(s, k) :: 0 < ClassOf(d) as nat <= k
  { if k > 0 { UpToHas(s, k - 1); OfClassHas(s, k); } }

  lemma UpToIsOrdered(s: string, k: nat)
    requires k >= 255 && forall i | 0 <= i < |s| :: ClassOf(s[i]) != 0
    ensures UpTo(s, k) == Ordered(s)
  {
    if |s| == 0 { NothingUpTo(s, k); return; }
    hide UpTo, Ordered, Insert;
    var before, c := s[..|s| - 1], s[|s| - 1];
    UpToIsOrdered(before, k);
    assert s == before + [c];
    UpToInserts(before, c, k);
    OrderedLast(before, c);
  }

  lemma NothingUpTo(s: string, k: nat)
    requires |s| == 0
    ensures UpTo(s, k) == ""
  { if k > 0 { NothingUpTo(s, k - 1); } }

  lemma UpToInserts(s: string, c: char, k: nat)
    requires ClassOf(c) != 0
    ensures UpTo(s + [c], k) == if k < ClassOf(c) as nat then UpTo(s, k) else Insert(UpTo(s, k), c)
  {
    hide Insert, OfClass;
    if k == 0 { return; }
    UpToInserts(s, c, k - 1);
    OfClassLast(s, c, k);
    var lower, these := UpTo(s, k - 1), OfClass(s, k);
    if k == ClassOf(c) as nat {
      UpToHas(s, k);
      InsertAtEnd(lower + these, c);
      assert lower + (these + [c]) == lower + these + [c];
    } else if k > ClassOf(c) as nat {
      OfClassHas(s, k);
      InsertBelow(lower, these, c);
    }
  }

  lemma InsertAtEnd(s: string, c: char)
    requires forall d | d in s :: ClassOf(d) <= ClassOf(c)
    ensures Insert(s, c) == s + [c]
  { if |s| > 0 { assert s[|s| - 1] in s; } }

  // c goes before all that have a higher class.
  lemma InsertBelow(s: string, higher: string, c: char)
    requires ClassOf(c) != 0 && forall d | d in higher :: ClassOf(d) > ClassOf(c)
    ensures Insert(s + higher, c) == Insert(s, c) + higher
  {
    if |higher| == 0 { assert s + higher == s; return; }
    var before, d := higher[..|higher| - 1], higher[|higher| - 1];
    assert d in higher;
    assert (s + higher)[..|s| + |higher| - 1] == s + before;
    InsertBelow(s, before, c);
  }

  function Nfd(s: string): string { Ordered(Decompose(s)) }
  by method {
    var n := Size(s);
    var i: uint32 := 0;
    while i < n && s[i] < '\U{C0}'
      invariant i <= n && forall k | 0 <= k < i :: s[k] < '\U{C0}'
    { i := i + 1; }
    if i == n { LatinStays(s); return s; }
    return Ordered(Decompose(s));
  }

  // ---------------------------------------------------------------- NFC

  // What was read, in two parts: the last character of `done` is the one that the next mark may join, and `rest` has the marks behind it.
  datatype Joined = Joined(done: string, rest: string) {
    function Text(): string { done + rest }
  }

  // c becomes one with the last letter, when nothing between them is in the way: no mark of the same class, or of a higher one.
  function Step(j: Joined, c: char): Joined {
    var n := |j.done|;
    if n > 0 && (|j.rest| == 0 || ClassOf(j.rest[|j.rest| - 1]) < ClassOf(c)) && Both(j.done[n - 1], c) != '\0' then
      Joined(j.done[..n - 1] + [Both(j.done[n - 1], c)], j.rest)
    else if ClassOf(c) == 0 then Joined(j.done + j.rest + [c], "")
    else Joined(j.done, j.rest + [c])
  }

  ghost function Join(j: Joined, s: string): Joined {
    if |s| == 0 then j else Step(Join(j, s[..|s| - 1]), s[|s| - 1])
  }

  lemma JoinLast(j: Joined, s: string, c: char)
    ensures Join(j, s + [c]) == Step(Join(j, s), c)
  { assert (s + [c])[..|s|] == s; }

  const Nothing := Joined("", "")

  // The Canonical Composition Algorithm, for a text in NFD.
  function Compose(s: string): string { Join(Nothing, s).Text() }
  by method {
    hide Join, Step;
    var n := Size(s);
    var a := new char[n];
    var last: uint32, count: uint32 := 0, 0;    // a[..last] is `done`, a[last..count] is `rest`
    assert Join(Nothing, s[..0]) == Nothing by { reveal Join; }
    for i: uint32 := 0 to n
      invariant last <= count <= i
      invariant Join(Nothing, s[..i]) == Joined(a[..last], a[last..count])
    {
      OneMore(s, 0, i as nat);
      JoinLast(Nothing, s[..i], s[i]);
      last, count := StepInto(a, last, count, s[i]);
    }
    assert s[..n] == s;
    assert a[..last] + a[last..count] == a[..count];
    return a[..count];
  }

  method StepInto(a: array<char>, last: uint32, count: uint32, c: char) returns (newLast: uint32, newCount: uint32)
    requires last <= count && (count as int) < a.Length <= Most
    modifies a
    ensures newLast <= newCount <= count + 1
    ensures Joined(a[..newLast], a[newLast..newCount]) == Step(old(Joined(a[..last], a[last..count])), c)
  {
    var k := ClassOf(c);
    ghost var j := Joined(a[..last], a[last..count]);
    assert last > 0 ==> j.done[last - 1] == a[last - 1];
    assert last < count ==> j.rest[|j.rest| - 1] == a[count - 1];
    if last > 0 && (last == count || ClassOf(a[count - 1]) < k) {
      var both := Both(a[last - 1], c);
      if both != '\0' {
        assert Step(j, c) == Joined(j.done[..last - 1] + [both], j.rest);
        a[last - 1] := both;
        assert a[..last] == j.done[..last - 1] + [both];
        assert a[last..count] == j.rest;
        return last, count;
      }
    }
    a[count] := c;
    if k == 0 {
      assert Step(j, c) == Joined(j.done + j.rest + [c], "");
      assert a[..count + 1] == j.done + j.rest + [c];
      assert a[count + 1..count + 1] == "";
      return count + 1, count + 1;
    }
    assert Step(j, c) == Joined(j.done, j.rest + [c]);
    assert a[..last] == j.done;
    assert a[last..count + 1] == j.rest + [c];
    return last, count + 1;
  }

  const Enough: uint32 := 32

  // What is steady stays. The rest is calculated in pieces, each from something steady on.
  function Nfc(s: string): string { Compose(Nfd(s)) }
  by method {
    hide Compose, Nfd, Ordered, Insert, Decompose, Join, Step;
    var n := Size(s);
    var i := SteadyFrom(s, 0, n);
    assert s[0..i] == s[..i] && s[..n] == s;
    if i == n { return s; }
    var out := new Buffer<char>(32);
    var from: uint32 := 0;      // what is before it is done
    AllSteady(s[..0]);
    while from < n
      invariant from <= i <= n && out.Valid() && fresh(out.Own())
      invariant out.all == Compose(Nfd(s[..from]))
      invariant forall k | from <= k < i :: Steady(s[k])
      invariant from == 0 || from == n || Steady(s[from])
      decreases n - from
    {
      if i == n {
        AllSteady(s[from..n]);
        NfcSplit(s[..from], s[from..n]);
        assert s[..n] == s[..from] + s[from..n];
        out.PutPart(s, from, n);
        from := n;
        break;
      }
      // The last steady one may become something else with the mark behind it.
      var piece := if i > from then i - 1 else from;
      AllSteady(s[from..piece]);
      NfcSplitAt(s, from, piece);
      out.PutPart(s, from, piece);
      var end := i + 1;
      while end < n && (end - i < Enough || !Steady(s[end]))
        invariant i < end <= n
      { end := end + 1; }
      NfcSplitAt(s, piece, end);
      var done := Compose(Nfd(s[piece..end]));
      out.PutAll(done);
      from := end;
      i := SteadyFrom(s, end, n);
    }
    var all := out.Contents();
    return all;
  }

  method SteadyFrom(s: string, from: uint32, n: uint32) returns (i: uint32)
    requires from as int <= n as int == |s| <= Most
    ensures from <= i <= n && forall k | from <= k < i :: Steady(s[k])
    ensures from == 0 ==> Compose(Nfd(s[..i])) == s[..i]
    ensures i == n || !Steady(s[i])
  {
    i := from;
    while i < n && Steady(s[i])
      invariant from <= i <= n && forall k | from <= k < i :: Steady(s[k])
    { i := i + 1; }
    if from == 0 { AllSteady(s[..i]); }
  }

  lemma NfcSplitAt(s: string, from: uint32, to: uint32)
    requires from as int <= to as int <= |s| <= Most
    requires from == 0 || from == to || Steady(s[from])
    ensures Compose(Nfd(s[..to])) == Compose(Nfd(s[..from])) + Compose(Nfd(s[from..to]))
  {
    assert s[..to] == s[..from] + s[from..to];
    NfcSplit(s[..from], s[from..to]);
  }

  // ---------------------------------------------------------------- NFD is in order, and nothing is lost

  lemma OrderedLast(s: string, c: char)
    ensures Ordered(s + [c]) == Insert(Ordered(s), c)
  { assert (s + [c])[..|s|] == s; }

  lemma DecomposeLast(s: string, c: char)
    ensures Decompose(s + [c]) == Decompose(s) + Decomposed(c)
  { assert (s + [c])[..|s|] == s; }

  lemma InsertOrders(s: string, c: char)
    requires IsOrdered(s)
    ensures IsOrdered(Insert(s, c))
    ensures var r := Insert(s, c); |r| == |s| + 1 && (r[|s|] == c || (|s| > 0 && r[|s|] == s[|s| - 1]))
  {
    if |s| == 0 || Stays(s[|s| - 1], c) { return; }
    var before := s[..|s| - 1];
    InsertOrders(before, c);
    var r := Insert(before, c);
    assert forall i | 0 < i < |before| :: before[i] == s[i];
    assert Stays(r[|before|], s[|s| - 1]);
  }

  lemma OrderedIsOrdered(s: string)
    ensures IsOrdered(Ordered(s))
  {
    if |s| > 0 {
      OrderedIsOrdered(s[..|s| - 1]);
      InsertOrders(Ordered(s[..|s| - 1]), s[|s| - 1]);
    }
  }

  // The same characters, each as often.
  lemma OrderedKeepsAll(s: string)
    ensures multiset(Ordered(s)) == multiset(s) && |Ordered(s)| == |s|
  {
    if |s| == 0 { OrderedStays(s); return; }
    hide Ordered, Insert;
    var before, c := s[..|s| - 1], s[|s| - 1];
    assert s == before + [c];
    OrderedKeepsAll(before);
    OrderedLast(before, c);
    InsertKeepsAll(Ordered(before), c);
  }

  lemma InsertKeepsAll(s: string, c: char)
    ensures multiset(Insert(s, c)) == multiset(s) + multiset{c} && |Insert(s, c)| == |s| + 1
  {
    if |s| > 0 && !Stays(s[|s| - 1], c) {
      InsertKeepsAll(s[..|s| - 1], c);
      assert s == s[..|s| - 1] + [s[|s| - 1]];
    }
  }

  // The letters (class 0) and the marks of one class.
  ghost function Only(s: string, k: uint8): string {
    if |s| == 0 then ""
    else
      var c := s[|s| - 1];
      Only(s[..|s| - 1], k) + (if ClassOf(c) == 0 || ClassOf(c) == k then [c] else "")
  }

  // Marks of one class stay in their order, and behind the same letter.
  lemma OrderedIsStable(s: string, k: uint8)
    ensures Only(Ordered(s), k) == Only(s, k)
  {
    if |s| > 0 {
      var before := s[..|s| - 1];
      OrderedIsStable(before, k);
      InsertIsStable(Ordered(before), s[|s| - 1], k);
      var more := Ordered(before) + [s[|s| - 1]];
      assert more[..|more| - 1] == Ordered(before);
    }
  }

  lemma InsertIsStable(s: string, c: char, k: uint8)
    ensures Only(Insert(s, c), k) == Only(s + [c], k)
  {
    if |s| == 0 || Stays(s[|s| - 1], c) { return; }
    var before, last := s[..|s| - 1], s[|s| - 1];
    InsertIsStable(before, c, k);
    assert (before + [c])[..|before|] == before;
    assert (s + [c])[..|s|] == s;
    var r := Insert(before, c);
    assert (r + [last])[..|r|] == r;
  }

  // ---------------------------------------------------------------- a text in two parts

  lemma DecomposeSplit(a: string, b: string)
    ensures Decompose(a + b) == Decompose(a) + Decompose(b)
  {
    if |b| == 0 { assert a + b == a; return; }
    var before := b[..|b| - 1];
    DecomposeSplit(a, before);
    assert (a + b)[..|a + b| - 1] == a + before;
  }

  // Each mark belongs to the letter before it: what is before a letter is sorted for itself.
  lemma OrderedSplit(a: string, b: string)
    requires |a| == 0 || |b| == 0 || ClassOf(a[|a| - 1]) == 0 || ClassOf(b[0]) == 0
    ensures Ordered(a + b) == Ordered(a) + Ordered(b)
  {
    hide Ordered, Insert;
    if |b| == 0 { OrderedStays(b); assert a + b == a; return; }
    if |a| == 0 { OrderedStays(a); assert a + b == b; return; }
    var before, c := b[..|b| - 1], b[|b| - 1];
    assert a + b == (a + before) + [c] && b == before + [c];
    OrderedSplit(a, before);
    OrderedLast(a + before, c);
    OrderedLast(before, c);
    if ClassOf(a[|a| - 1]) == 0 { LetterStaysLast(a); } else if |before| > 0 { LetterStaysFirst(before); } else { OrderedStays(before); }
    if ClassOf(a[|a| - 1]) != 0 { OrderedKeepsAll(a); }
    InsertSplit(Ordered(a), Ordered(before), c);
  }

  lemma InsertSplit(a: string, b: string, c: char)
    requires |a| > 0
    requires ClassOf(a[|a| - 1]) == 0 || (if |b| == 0 then ClassOf(c) == 0 else ClassOf(b[0]) == 0)
    ensures Insert(a + b, c) == a + Insert(b, c)
  {
    if |b| == 0 { assert a + b == a; return; }
    assert (a + b)[..|a + b| - 1] == a + b[..|b| - 1];
    if !Stays(b[|b| - 1], c) { InsertSplit(a, b[..|b| - 1], c); }
  }

  lemma LetterStaysLast(s: string)
    requires |s| > 0 && ClassOf(s[|s| - 1]) == 0
    ensures Ordered(s) == Ordered(s[..|s| - 1]) + [s[|s| - 1]]
  {}

  lemma LetterStays(s: string, c: char)
    requires ClassOf(c) == 0
    ensures Ordered(s + [c]) == Ordered(s) + [c]
  { OrderedLast(s, c); }

  lemma LetterStaysFirst(s: string)
    requires |s| > 0 && ClassOf(s[0]) == 0
    ensures |Ordered(s)| > 0 && Ordered(s)[0] == s[0]
  {
    if |s| > 1 {
      var before := s[..|s| - 1];
      LetterStaysFirst(before);
      OrderedKeepsAll(before);
      InsertKeepsFirst(Ordered(before), s[|s| - 1]);
    }
  }

  lemma InsertKeepsFirst(s: string, c: char)
    requires |s| > 0 && ClassOf(s[0]) == 0
    ensures |Insert(s, c)| > 0 && Insert(s, c)[0] == s[0]
  {
    if |s| > 1 && !Stays(s[|s| - 1], c) { InsertKeepsFirst(s[..|s| - 1], c); }
  }

  // ---------------------------------------------------------------- NFD once more changes nothing

  ghost predicate AllWhole(s: string) { forall c | c in s :: Whole(c) }

  lemma WholeStays(s: string)
    requires AllWhole(s)
    ensures Decompose(s) == s
  {
    if |s| > 0 {
      WholeStays(s[..|s| - 1]);
      WholeIsItself(s[|s| - 1]);
    }
  }

  lemma DecomposeIsWhole(s: string)
    ensures AllWhole(Decompose(s))
  {
    if |s| > 0 {
      DecomposeIsWhole(s[..|s| - 1]);
      PartsAreWhole(s[|s| - 1]);
    }
  }

  lemma NfdIsWhole(s: string)
    ensures AllWhole(Nfd(s))
  {
    DecomposeIsWhole(s);
    OrderedKeepsAll(Decompose(s));
    forall c | c in Nfd(s) ensures Whole(c) { assert c in multiset(Nfd(s)); }
  }

  lemma NfdTwice(s: string)
    ensures Nfd(Nfd(s)) == Nfd(s)
  {
    NfdIsWhole(s);
    WholeStays(Nfd(s));
    OrderedIsOrdered(Decompose(s));
    OrderedStays(Nfd(s));
  }

  // ---------------------------------------------------------------- NFC keeps the meaning

  // For marks of different classes it does not matter which one comes first.
  lemma InsertBoth(s: string, c: char, d: char)
    requires 0 < ClassOf(d) < ClassOf(c)
    ensures Insert(Insert(s, c), d) == Insert(Insert(s, d), c)
  {
    if |s| == 0 { assert Insert("" + [c], d) == Insert("", d) + [c]; return; }
    var before, last := s[..|s| - 1], s[|s| - 1];
    if ClassOf(last) > ClassOf(c) {
      InsertBoth(before, c, d);
      assert (Insert(before, c) + [last])[..|Insert(before, c)|] == Insert(before, c);
      assert (Insert(before, d) + [last])[..|Insert(before, d)|] == Insert(before, d);
    } else {
      assert Insert(s, c) == s + [c];
      assert (s + [c])[..|s|] == s;
      assert Insert(s + [c], d) == Insert(s, d) + [c];
      var other := Insert(s, d);
      assert |other| > 0 && Stays(other[|other| - 1], c);
    }
  }

  lemma Past(s: string, c: char, marks: string)
    requires forall d | d in marks :: 0 < ClassOf(d) < ClassOf(c)
    ensures Ordered(s + [c] + marks) == Ordered(s + marks + [c])
  {
    hide Ordered, Insert;
    if |marks| == 0 { assert s + [c] + marks == s + marks + [c]; return; }
    var before, d := marks[..|marks| - 1], marks[|marks| - 1];
    assert marks == before + [d];
    calc {
      Ordered(s + [c] + marks);
      { assert s + [c] + marks == s + [c] + before + [d]; OrderedLast(s + [c] + before, d); }
      Insert(Ordered(s + [c] + before), d);
      { Past(s, c, before); }
      Insert(Ordered(s + before + [c]), d);
      { OrderedLast(s + before, c); }
      Insert(Insert(Ordered(s + before), c), d);
      { InsertBoth(Ordered(s + before), c, d); }
      Insert(Insert(Ordered(s + before), d), c);
      { OrderedLast(s + before, d); assert s + before + [d] == s + marks; }
      Insert(Ordered(s + marks), c);
      { OrderedLast(s + marks, c); }
      Ordered(s + marks + [c]);
    }
  }

  // The marks that did not become one with their letter.
  ghost predicate AreMarks(s: string) {
    && (forall c | c in s :: Whole(c) && ClassOf(c) > 0)
    && IsOrdered(s)
  }

  // What was put together, taken apart and sorted again, is what was read.
  lemma JoinKeeps(s: string)
    requires IsOrdered(s) && AllWhole(s)
    ensures Keeps(Join(Nothing, s), s)
  {
    hide Decompose, Step;
    if |s| == 0 { NothingKeeps(s); return; }
    var before, c := s[..|s| - 1], s[|s| - 1];
    assert s == before + [c];
    OrderedBefore(before, c);
    JoinKeeps(before);
    StepKeeps(Join(Nothing, before), before, c);
  }

  lemma NothingKeeps(s: string)
    requires |s| == 0
    ensures Keeps(Nothing, s)
  { assert Nothing.Text() == ""; assert s == ""; assert Decompose("") == ""; assert Ordered("") == ""; }

  // j has all of s, and the marks that wait are not above the last character of s.
  ghost predicate Keeps(j: Joined, s: string) {
    && Ordered(Decompose(j.Text())) == s
    && AreMarks(j.rest)
    && (|j.rest| > 0 ==> |s| > 0 && ClassOf(j.rest[|j.rest| - 1]) <= ClassOf(s[|s| - 1]))
  }

  lemma StepKeeps(j: Joined, s: string, c: char)
    requires IsOrdered(s + [c]) && Whole(c) && Keeps(j, s)
    ensures Keeps(Step(j, c), s + [c])
  {
    hide Ordered, Insert, Decompose;
    var n := |j.done|;
    Put(s, c);
    if n > 0 && (|j.rest| == 0 || ClassOf(j.rest[|j.rest| - 1]) < ClassOf(c)) && Both(j.done[n - 1], c) != '\0' {
      StepJoins(j, s, c);
    } else {
      var k := Step(j, c);
      assert k.Text() == j.Text() + [c];
      DecomposeLast(j.Text(), c);
      WholeIsItself(c);
      OrderedLast(Decompose(j.Text()), c);
      assert (s + [c])[|s|] == c;
      if |j.rest| > 0 { assert (s + [c])[|s| - 1] == s[|s| - 1]; }
      if ClassOf(c) != 0 { MoreMarks(j.rest, c); }
    }
  }

  lemma MoreMarks(marks: string, c: char)
    requires AreMarks(marks) && Whole(c) && ClassOf(c) > 0 && (|marks| > 0 ==> ClassOf(marks[|marks| - 1]) <= ClassOf(c))
    ensures AreMarks(marks + [c])
  {
    var more := marks + [c];
    forall i | 0 < i < |more| ensures Stays(more[i - 1], more[i]) {
      if i < |marks| { assert Stays(marks[i - 1], marks[i]); }
    }
  }

  lemma StepJoins(j: Joined, s: string, c: char)
    requires Whole(c) && Insert(s, c) == s + [c]
    requires Ordered(Decompose(j.Text())) == s && AreMarks(j.rest)
    requires var n := |j.done|; n > 0 && (|j.rest| == 0 || ClassOf(j.rest[|j.rest| - 1]) < ClassOf(c)) && Both(j.done[n - 1], c) != '\0'
    ensures Ordered(Decompose(Step(j, c).Text())) == s + [c]
  {
    hide Ordered, Insert, Decompose;
    var front, letter := j.done[..|j.done| - 1], j.done[|j.done| - 1];
    var both, apart := Both(letter, c), Decompose(front) + Decomposed(letter);
    WholeStays(j.rest);
    calc {
      Decompose(Step(j, c).Text());
      { assert Step(j, c).Text() == front + [both] + j.rest; Three(front, both, j.rest); }
      Decompose(front) + Decomposed(both) + j.rest;
      { BothIsBoth(letter, c); }
      Decompose(front) + (Decomposed(letter) + [c]) + j.rest;
      apart + [c] + j.rest;
    }
    assert Decompose(j.Text()) == apart + j.rest by { assert j.Text() == front + [letter] + j.rest; Three(front, letter, j.rest); }
    MarksAreBelow(j.rest, c);
    Past(apart, c, j.rest);
    OrderedLast(apart + j.rest, c);
  }

  lemma OrderedBefore(s: string, c: char)
    requires IsOrdered(s + [c])
    ensures IsOrdered(s)
  {
    forall i | 0 < i < |s| ensures Stays(s[i - 1], s[i]) { assert Stays((s + [c])[i - 1], (s + [c])[i]); }
  }

  lemma Put(s: string, c: char)
    requires IsOrdered(s + [c])
    ensures Insert(s, c) == s + [c]
  {
    if |s| > 0 { assert (s + [c])[|s| - 1] == s[|s| - 1] && (s + [c])[|s|] == c; }
  }

  lemma Three(front: string, c: char, rest: string)
    requires Decompose(rest) == rest
    ensures Decompose(front + [c] + rest) == Decompose(front) + Decomposed(c) + rest
  {
    DecomposeSplit(front + [c], rest);
    assert (front + [c])[..|front|] == front;
  }

  lemma MarksAreBelow(marks: string, c: char)
    requires AreMarks(marks) && (|marks| > 0 ==> ClassOf(marks[|marks| - 1]) < ClassOf(c))
    ensures forall d | d in marks :: 0 < ClassOf(d) < ClassOf(c)
  {
    if |marks| > 1 {
      var before := marks[..|marks| - 1];
      assert Stays(marks[|marks| - 2], marks[|marks| - 1]);
      MarksAreBelow(before, c);
    }
  }

  lemma NfcKeepsMeaning(s: string)
    ensures Nfd(Nfc(s)) == Nfd(s)
  {
    NfdIsWhole(s);
    OrderedIsOrdered(Decompose(s));
    JoinKeeps(Nfd(s));
  }

  lemma NfcTwice(s: string)
    ensures Nfc(Nfc(s)) == Nfc(s)
  { NfcKeepsMeaning(s); }

  // Two texts are the same for Unicode when their NFD is: then, and only then, they have the same NFC.
  lemma SameInBoth(a: string, b: string)
    ensures Nfd(a) == Nfd(b) <==> Nfc(a) == Nfc(b)
  { NfcKeepsMeaning(a); NfcKeepsMeaning(b); }

  // ---------------------------------------------------------------- what is steady

  // Alone it is the same in NFC, and it joins nothing before it.
  lemma SteadyAlone(c: char)
    requires Steady(c)
    ensures Ordered(Decomposed(c)) == Decomposed(c) && Steady(Decomposed(c)[0]) && ClassOf(Decomposed(c)[0]) == 0
    ensures Join(Nothing, Decomposed(c)) == Joined([c], "")
    decreases Rank(c as uint32)
  {
    var s := Decomposed(c);
    if Whole(c) {
      WholeIsItself(c);
      SteadyHasNoClass(c);
      assert Join(Nothing, s[..0]) == Nothing;
      return;
    }
    var a, b := SteadyParts(c);
    SteadyAlone(a);
    var first := Decomposed(a);
    assert s[..|s| - 1] == first;
    assert Ordered(s) == Insert(first, b);
    assert Join(Nothing, s) == Step(Joined([a], ""), b);
  }

  lemma SteadyHasNoClass(c: char)
    requires Steady(c)
    ensures ClassOf(c) == 0
  { reveal Steady(), ClassOf(); }

  // The two parts of a steady character, of which the first is steady.
  lemma SteadyParts(c: char) returns (a: char, b: char)
    requires Steady(c) && !Whole(c)
    ensures Rank(a as uint32) < Rank(c as uint32) && Steady(a) && Decomposed(c) == Decomposed(a) + [b] && Both(a, b) == c && c != '\0'
    ensures Stays(Decomposed(a)[|Decomposed(a)| - 1], b)
  {
    reveal Steady(), Whole(), Decomposed(), Both(), ClassOf();
    var x := c as uint32;
    LatinIsPlain(x);
    AllHold(x);
    a, b := FirstOf(x) as char, SecondOf(x) as char;
    LatinIsPlain(a as uint32);
    LatinIsPlain(b as uint32);
    AllHold(a as uint32);
    LatinIsPlain(SecondOf(a as uint32));
  }

  lemma StepAfter(before: string, j: Joined, c: char)
    requires |j.done| > 0
    ensures Step(Joined(before + j.done, j.rest), c) == Joined(before + Step(j, c).done, Step(j, c).rest)
  {
    var n := |j.done|;
    assert (before + j.done)[..|before| + n - 1] == before + j.done[..n - 1];
  }

  lemma StepHasLetter(j: Joined, c: char)
    requires |j.done| > 0
    ensures |Step(j, c).done| > 0
  {}

  // A steady character begins anew, whatever was before it.
  lemma JoinAnew(j: Joined, s: string)
    requires |s| > 0 && Steady(s[0])
    ensures var k := Join(Nothing, s); |k.done| > 0 && Join(j, s) == Joined(j.Text() + k.done, k.rest)
  {
    var before, c := s[..|s| - 1], s[|s| - 1];
    if |s| == 1 {
      SteadyHasNoClass(c);
      if |j.done| > 0 && Both(j.done[|j.done| - 1], c) != '\0' { BothIsBoth(j.done[|j.done| - 1], c); }
      assert Join(j, before) == j && Join(Nothing, before) == Nothing;
      return;
    }
    JoinAnew(j, before);
    var k := Join(Nothing, before);
    StepAfter(j.Text(), k, c);
    StepHasLetter(k, c);
  }

  lemma JoinSplit(j: Joined, a: string, b: string)
    ensures Join(j, a + b) == Join(Join(j, a), b)
  {
    if |b| == 0 { assert a + b == a; return; }
    JoinSplit(j, a, b[..|b| - 1]);
    assert (a + b)[..|a + b| - 1] == a + b[..|b| - 1];
  }

  lemma DecomposeFirst(s: string)
    requires |s| > 0
    ensures |Decompose(s)| > 0 && Decompose(s)[0] == Decomposed(s[0])[0]
  {
    if |s| > 1 { DecomposeFirst(s[..|s| - 1]); } else { assert Decompose(s[..0]) == ""; }
  }

  lemma ComposeSplit(a: string, b: string)
    requires |b| > 0 && Steady(b[0])
    ensures Compose(a + b) == Compose(a) + Compose(b)
  {
    hide Join, Step;
    var j, k := Join(Nothing, a), Join(Nothing, b);
    JoinSplit(Nothing, a, b);
    JoinAnew(j, b);
    assert Join(Nothing, a + b) == Joined(j.Text() + k.done, k.rest);
    assert (j.Text() + k.done) + k.rest == j.Text() + (k.done + k.rest);
  }

  lemma NfcSplit(a: string, b: string)
    requires |a| == 0 || |b| == 0 || Steady(b[0])
    ensures Compose(Nfd(a + b)) == Compose(Nfd(a)) + Compose(Nfd(b))
  {
    hide Nfd, Compose;
    if |b| == 0 { NothingStays(b); assert a + b == a; return; }
    if |a| == 0 { NothingStays(a); assert a + b == b; return; }
    NfdSplit(a, b);
    ComposeSplit(Nfd(a), Nfd(b));
  }

  lemma NothingStays(s: string)
    requires |s| == 0
    ensures Nfd(s) == "" && Compose(Nfd(s)) == ""
  { assert s == ""; }

  lemma NfdSplit(a: string, b: string)
    requires |b| > 0 && Steady(b[0])
    ensures Nfd(a + b) == Nfd(a) + Nfd(b) && |Nfd(b)| > 0 && Steady(Nfd(b)[0])
  {
    hide Ordered, Insert, Decompose, Join, Step;
    DecomposeSplit(a, b);
    DecomposeFirst(b);
    SteadyAlone(b[0]);
    OrderedSplit(Decompose(a), Decompose(b));
    LetterStaysFirst(Decompose(b));
  }

  lemma AllSteady(s: string)
    requires forall i | 0 <= i < |s| :: Steady(s[i])
    ensures Compose(Nfd(s)) == s
  {
    if |s| == 0 { assert s == ""; return; }
    var before, c := s[..|s| - 1], s[|s| - 1];
    hide Ordered, Insert, Decompose, Join, Step, Compose, Nfd;
    AllSteady(before);
    assert s == before + [c];
    NfcSplit(before, [c]);
    OneSteady(c);
  }

  lemma OneSteady(c: char)
    requires Steady(c)
    ensures Compose(Nfd([c])) == [c]
  {
    hide Ordered, Insert, Join, Step;
    SteadyAlone(c);
    assert Decompose([c]) == Decomposed(c) by { DecomposeLast("", c); assert "" + [c] == [c]; }
    assert Joined([c], "").Text() == [c];
  }

  // ---------------------------------------------------------------- what programs meet most

  lemma LatinStays(s: string)
    requires forall c | c in s :: c < '\U{C0}'
    ensures Nfd(s) == s && Compose(s) == s
  {
    forall i | 0 <= i < |s| ensures Steady(s[i]) && ClassOf(s[i]) == 0 && Whole(s[i]) {
      assert s[i] in s;
      reveal Steady(), ClassOf(), Whole();
    }
    AllSteady(s);
    WholeStays(s);
    OrderedStays(s);
  }

  lemma Hangul(c: char)
    requires '\U{AC00}' <= c < '\U{D7A4}'
    ensures Compose(Nfd([c])) == [c]
    ensures var i := c as int - 0xAC00; var first, vowel := (0x1100 + i / 588) as char, (0x1161 + i % 588 / 28) as char;
            && Nfd([c]) == [first, vowel] + (if i % 28 == 0 then "" else [(0x11A7 + i % 28) as char])
            && Nfc(Nfd([c])) == [c]
  {
    assert Steady(c) by { reveal Steady(); HangulIsPlain(c as uint32); }
    AllSteady([c]);
    NfdTwice([c]);
    SyllableDecomposed(c);
    var all := Decomposed(c);
    assert Decompose([c]) == all by { DecomposeLast("", c); assert "" + [c] == [c]; }
    OrderedStays(all);
  }

  lemma SyllableDecomposed(c: char)
    requires '\U{AC00}' <= c < '\U{D7A4}'
    ensures var i := c as int - 0xAC00; var first, vowel := (0x1100 + i / 588) as char, (0x1161 + i % 588 / 28) as char;
            Decomposed(c) == [first, vowel] + (if i % 28 == 0 then "" else [(0x11A7 + i % 28) as char])
    ensures forall d | d in Decomposed(c) :: ClassOf(d) == 0
  {
    var i := c as int - 0xAC00;
    Divisions(i);
    SyllableParts((c as int - i % 28) as char);
    SyllableParts(c);
    forall d | d in Decomposed(c) ensures ClassOf(d) == 0 { reveal ClassOf(); HangulIsPlain(d as uint32); }
  }

  lemma Divisions(i: nat)
    ensures (i - i % 28) % 28 == 0 && (i - i % 28) / 588 == i / 588 && (i - i % 28) % 588 / 28 == i % 588 / 28
  {}

  lemma SyllableParts(c: char)
    requires '\U{AC00}' <= c < '\U{D7A4}'
    ensures var i := c as int - 0xAC00;
            Decomposed(c) == if i % 28 != 0 then Decomposed((c as int - i % 28) as char) + [(0x11A7 + i % 28) as char]
                             else [(0x1100 + i / 588) as char, (0x1161 + i % 588 / 28) as char]
  {
    reveal Decomposed(), SyllableFirst(), SyllableSecond();
    var i := c as int - 0xAC00;
    if i % 28 == 0 { HangulIsPlain((0x1100 + i / 588) as uint32); }
  }
}
