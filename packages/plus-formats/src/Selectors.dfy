// Plus.Selectors: finds elements as CSS does, "table.prices tr > td:first-child". What a selector means is `Holds`; what looks for it goes through the page once, however many
// words it has, and the two are proved to be the same.
module Plus.Selectors {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Buffers
  import Plain = Text
  import Toml
  import Url
  import Format
  import Sort
  import Parse
  import Tokens = HtmlTokens
  import X = Xml
  import Std.Arithmetic.DivMod

  type Xml = X.Xml

  // How a step is joined to the one before it. First: there is none.
  datatype Link = First | Within | ChildOf | After | NextTo

  datatype How = IsThere | Equal | Word | Start | End | Part | Language

  datatype Test =
    | Name(name: string, written: string)
    | Class(name: string)
    | Attribute(name: string, written: string, how: How, value: string, isAnyCase: bool)
    | Nth(every: int, first: int, ofType: bool, fromEnd: bool)       // every * n + first, for a number n from 0
    | Empty
    | Root
    | AnyOf(options: seq<Tests>)
    | NoneOf(options: seq<Tests>)

  // All of these.
  datatype Tests = Tests(all: seq<Test>)

  datatype Step = Step(link: Link, tests: seq<Test>, isLast: bool)

  // The steps of all alternatives, "h1, h2", one after the other.
  type Selector = s: seq<Step> | IsSelector(s)

  ghost predicate IsSelector(s: seq<Step>) { s == [] || s[0].link == First }

  // ---------------------------------------------------------------- what it means

  // An element in its page: the i-th of `items`, which are in `above`.
  datatype Spot = Spot(items: seq<Xml>, i: nat, above: Option<Spot>)

  ghost predicate IsSpot(p: Spot) { p.i < |p.items| && p.items[p.i].Element? && (p.above.Some? ==> IsSpot(p.above.value)) }

  ghost function Depth(p: Spot): nat { if p.above.None? then 0 else 1 + Depth(p.above.value) }

  // Up to step k, for this element.
  ghost predicate Holds(steps: Selector, k: nat, p: Spot)
    requires k < |steps| && IsSpot(p)
    decreases Depth(p), p.i, k, 0
  {
    && Fits(steps[k].tests, p.items[p.i], PlaceOf(p.items, p.i, p.above.None?))
    && match steps[k].link
       case First => true
       case ChildOf => k > 0 && p.above.Some? && Holds(steps, k - 1, p.above.value)
       case Within => k > 0 && HoldsAbove(steps, k - 1, p)
       case NextTo => k > 0 && Before(p.items, p.i).Some? && Holds(steps, k - 1, p.(i := Before(p.items, p.i).value))
       case After => k > 0 && HoldsBefore(steps, k - 1, p)
  }

  // That the step before it holds where this one wants it.
  ghost predicate IsLinked(steps: Selector, k: nat, p: Spot)
    requires k < |steps| && IsSpot(p)
  {
    match steps[k].link
    case First => true
    case ChildOf => k > 0 && p.above.Some? && Holds(steps, k - 1, p.above.value)
    case Within => k > 0 && HoldsAbove(steps, k - 1, p)
    case NextTo => k > 0 && Before(p.items, p.i).Some? && Holds(steps, k - 1, p.(i := Before(p.items, p.i).value))
    case After => k > 0 && HoldsBefore(steps, k - 1, p)
  }

  // For one of those it is in.
  ghost predicate HoldsAbove(steps: Selector, k: nat, p: Spot)
    requires k < |steps| && IsSpot(p)
    decreases Depth(p), 0, 0, 1
  { p.above.Some? && (Holds(steps, k, p.above.value) || HoldsAbove(steps, k, p.above.value)) }

  // For one of those before it, in the same element.
  ghost predicate HoldsBefore(steps: Selector, k: nat, p: Spot)
    requires k < |steps| && IsSpot(p)
    decreases Depth(p), p.i, 0, 1
  { match Before(p.items, p.i) case None => false case Some(j) => Holds(steps, k, p.(i := j)) || HoldsBefore(steps, k, p.(i := j)) }

  // The element before the i-th, without the texts between them.
  function Before(items: seq<Xml>, i: nat): (r: Option<nat>)
    requires i <= |items|
    ensures r.Some? ==> r.value < i && items[r.value].Element?
  { if i == 0 then None else if items[i - 1].Element? then Some(i - 1) else Before(items, i - 1) }

  ghost predicate IsFound(steps: Selector, p: Spot)
    requires IsSpot(p)
  { exists k | 0 <= k < |steps| :: steps[k].isLast && Holds(steps, k, p) }

  // All of them, in the order of the page.
  ghost function Found(steps: Selector, items: seq<Xml>, above: Option<Spot>, i: nat): seq<Xml>
    requires i <= |items| && (above.Some? ==> IsSpot(above.value))
    decreases items, |items| - i
  {
    if i == |items| then []
    else if items[i].Text? then Found(steps, items, above, i + 1)
    else
      var p := Spot(items, i, above);
      (if IsFound(steps, p) then [items[i]] else []) + Found(steps, items[i].children, Some(p), 0) + Found(steps, items, above, i + 1)
  }

  // ---------------------------------------------------------------- one element

  // How many elements are before it, and in all; and the same for those with its name.
  datatype Place = Place(index: uint32, total: uint32, same: uint32, allSame: uint32, isRoot: bool)

  ghost function PlaceOf(items: seq<Xml>, i: nat, isRoot: bool): Place
    requires i < |items| && items[i].Element?
  { Place(Number(Count(items, i, None)), Number(Count(items, |items|, None)), Number(Count(items, i, Some(items[i].name))), Number(Count(items, |items|, Some(items[i].name))), isRoot) }

  // No sequence is longer than Buffers.Most.
  ghost function Number(n: nat): uint32 { if n <= Most as int then n as uint32 else 0 }

  // Of the first i, the elements with this name, or with any.
  ghost function Count(items: seq<Xml>, i: nat, name: Option<string>): (r: nat)
    requires i <= |items|
    ensures r <= i
  { if i == 0 then 0 else Count(items, i - 1, name) + (if items[i - 1].Element? && (name == None || name == Some(items[i - 1].name)) then 1 else 0) }

  predicate Fits(tests: seq<Test>, x: Xml, place: Place, k: nat := 0)
    requires x.Element? && k <= |tests|
    ensures Fits(tests, x, place, k) <==> forall j | k <= j < |tests| :: FitsOne(tests[j], x, place)
    decreases tests, |tests| - k
  { k == |tests| || (FitsOne(tests[k], x, place) && Fits(tests, x, place, k + 1)) }
  by method {
    for j := k to |tests|
      invariant forall m | k <= m < j :: FitsOne(tests[m], x, place)
    { if !FitsOne(tests[j], x, place) { return false; } }
    return true;
  }

  predicate FitsOne(test: Test, x: Xml, place: Place)
    requires x.Element?
    decreases test
  {
    match test
    case Name(name, written) => x.name == name || x.name == written
    case Class(name) => (match x.Attribute("class") case Some(all) => HasWord(all, name) case None => false)
    case Attribute(name, written, how, value, isAnyCase) =>
      (match AttributeOf(x, name, written)
       case None => false
       case Some(there) => if isAnyCase then IsLike(how, Plain.ToLowerAscii(there), Plain.ToLowerAscii(value)) else IsLike(how, there, value))
    case Nth(every, first, ofType, fromEnd) =>
      IsOneOf(NumberOf(place, ofType, fromEnd), every, first)
    case Empty => forall child <- x.children :: child == X.Text("")
    case Root => place.isRoot
    case AnyOf(options) => FitsAny(options, x, place, 0)
    case NoneOf(options) => !FitsAny(options, x, place, 0)
  }

  function AttributeOf(x: Xml, name: string, written: string): Option<string> { match x.Attribute(name) case Some(value) => Some(value) case None => if written == name then None else x.Attribute(written) }

  // From 1.
  function NumberOf(place: Place, ofType: bool, fromEnd: bool): int {
    if ofType then (if fromEnd then place.allSame as int - place.same as int else place.same as int + 1)
    else if fromEnd then place.total as int - place.index as int else place.index as int + 1
  }

  predicate FitsAny(options: seq<Tests>, x: Xml, place: Place, k: nat)
    requires x.Element? && k <= |options|
    ensures FitsAny(options, x, place, k) <==> exists j | k <= j < |options| :: Fits(options[j].all, x, place)
    decreases options, |options| - k
  { k < |options| && (Fits(options[k].all, x, place) || FitsAny(options, x, place, k + 1)) }
  by method {
    for j := k to |options|
      invariant forall m | k <= m < j :: !Fits(options[m].all, x, place)
    { if Fits(options[j].all, x, place) { return true; } }
    return false;
  }

  // Whether place == every * n + first for an n >= 0.
  predicate IsOneOf(place: int, every: int, first: int) {
    if every == 0 then place == first else if every > 0 then place >= first && (place - first) % every == 0 else place <= first && (first - place) % (-every) == 0
  }

  lemma IsOneOfMeans(place: int, every: int, first: int)
    ensures IsOneOf(place, every, first) <==> exists n: nat :: place == every * n + first
  {
    if IsOneOf(place, every, first) {
      if every == 0 { assert place == every * 0 + first; }
      else if every > 0 { var n: nat := (place - first) / every; assert place == every * n + first; }
      else { var n: nat := (first - place) / (-every); assert place == every * n + first; }
    }
    if n: nat :| place == every * n + first {
      if every > 0 { assert (place - first) == every * n; Exactly(n, every); }
      else if every < 0 { assert (first - place) == (-every) * n; Exactly(n, -every); }
    }
  }

  lemma Exactly(n: nat, d: int)
    requires d > 0
    ensures d * n >= 0 && (d * n) % d == 0
  { DivMod.LemmaModMultiplesBasicAuto(); assert (n * d) % d == 0; assert n * d == d * n; }

  predicate IsLike(how: How, there: string, value: string) {
    match how
    case IsThere => true
    case Equal => there == value
    case Word => HasWord(there, value)
    case Start => value != "" && value <= there
    case End => value != "" && Plain.EndsWith(there, value)
    case Part => value != "" && Plain.Contains(there, value)
    case Language => there == value || value + "-" <= there
  }

  predicate IsSpace(c: char) { c == ' ' || c == '\n' || c == '\t' || c == '\r' || c == '\U{C}' }

  // Whether it is one of the words of a class="...".
  predicate HasWord(all: string, word: string) { word != "" && exists i | 0 <= i <= |all| :: IsWordAt(all, word, i) }
  by method {
    var n := Size(all);
    var m := Size(word);
    if m == 0 || m > n { return false; }
    var i: uint32 := 0;
    // `i` is where a word may start.
    while i <= n - m
      invariant i <= n && (i == 0 || IsSpace(all[i - 1]))
      invariant forall k | 0 <= k < i as int :: !IsWordAt(all, word, k)
      decreases n - i
    {
      // Most words are something else at their first character.
      if all[i] == word[0] && IsWordAt(all, word, i as int) { return true; }
      ghost var from := i;
      while i < n && !IsSpace(all[i])
        invariant from <= i <= n && forall k | from as int <= k < i as int :: !IsSpace(all[k])
      { i := i + 1; }
      if i == n { return false; }
      i := i + 1;
    }
    return false;
  }

  predicate IsWordAt(all: string, word: string, i: nat)
    requires i <= |all|
  { i + |word| <= |all| && (i == 0 || IsSpace(all[i - 1])) && (i + |word| == |all| || IsSpace(all[i + |word|])) && word <= all[i..] && !HasSpace(word) }

  predicate HasSpace(s: string) { exists c <- s :: IsSpace(c) }
  by method {
    var n := Size(s);
    for i: uint32 := 0 to n
      invariant forall k | 0 <= k < i as int :: !IsSpace(s[k])
    { if IsSpace(s[i]) { return true; } }
    return false;
  }

  // ---------------------------------------------------------------- one time through the page

  // The steps that hold for something. []: none.
  type Flags = seq<bool>

  predicate Is(flags: Flags, k: int) { 0 <= k < |flags| && flags[k] }

  ghost predicate AreAbove(steps: Selector, flags: Flags, above: Option<Spot>)
    requires above.Some? ==> IsSpot(above.value)
  { forall k: nat | k < |steps| :: Is(flags, k) == (above.Some? && (Holds(steps, k, above.value) || HoldsAbove(steps, k, above.value))) }

  ghost predicate AreParent(steps: Selector, flags: Flags, above: Option<Spot>)
    requires above.Some? ==> IsSpot(above.value)
  { forall k: nat | k < |steps| :: Is(flags, k) == (above.Some? && Holds(steps, k, above.value)) }

  // For the element before the i-th.
  ghost predicate ArePrevious(steps: Selector, flags: Flags, items: seq<Xml>, i: nat, above: Option<Spot>)
    requires i <= |items| && (above.Some? ==> IsSpot(above.value))
  { forall k: nat | k < |steps| :: Is(flags, k) == (match Before(items, i) case None => false case Some(j) => Holds(steps, k, Spot(items, j, above))) }

  // For any before it.
  ghost predicate AreBefore(steps: Selector, flags: Flags, items: seq<Xml>, i: nat, above: Option<Spot>)
    requires i <= |items| && (above.Some? ==> IsSpot(above.value))
  {
    forall k: nat | k < |steps| :: Is(flags, k) == (match Before(items, i) case None => false case Some(j) => Holds(steps, k, Spot(items, j, above)) || HoldsBefore(steps, k, Spot(items, j, above)))
  }

  method Either(a: Flags, b: Flags) returns (r: Flags)
    ensures forall k :: Is(r, k) == (Is(a, k) || Is(b, k))
  {
    if a == [] { return b; }
    if b == [] { return a; }
    var n := Size(a);
    var m := Size(b);
    var most := if n < m then m else n;
    var both := new bool[most];
    for k: uint32 := 0 to most
      invariant forall j | 0 <= j < k as int :: both[j] == (Is(a, j) || Is(b, j))
    { both[k] := (k < n && a[k]) || (k < m && b[k]); }
    return both[..];
  }

  // What the tests of a selector want to know about the place.
  datatype Wants = Wants(total: bool, names: bool)

  predicate WantsTotal(tests: seq<Test>) { exists test <- tests :: WantsTotalOne(test) }

  predicate WantsTotalOne(test: Test) {
    match test case Nth(_, _, _, fromEnd) => fromEnd case AnyOf(options) => (exists o <- options :: WantsTotal(o.all)) case NoneOf(options) => (exists o <- options :: WantsTotal(o.all)) case _ => false
  }

  predicate WantsNames(tests: seq<Test>) { exists test <- tests :: WantsNamesOne(test) }

  predicate WantsNamesOne(test: Test) {
    match test case Nth(_, _, ofType, _) => ofType case AnyOf(options) => (exists o <- options :: WantsNames(o.all)) case NoneOf(options) => (exists o <- options :: WantsNames(o.all)) case _ => false
  }

  // Two places that are the same in what the tests want to know.
  ghost predicate AreAlike(a: Place, b: Place, total: bool, names: bool) {
    a.index == b.index && a.isRoot == b.isRoot && (total ==> a.total == b.total) && (names ==> a.same == b.same && (total ==> a.allSame == b.allSame))
  }

  lemma FitsAlike(tests: seq<Test>, x: Xml, a: Place, b: Place, total: bool, names: bool, k: nat)
    requires x.Element? && k <= |tests| && AreAlike(a, b, total, names) && (WantsTotal(tests) ==> total) && (WantsNames(tests) ==> names)
    ensures Fits(tests, x, a, k) == Fits(tests, x, b, k)
    decreases tests, |tests| - k
  {
    if k < |tests| {
      assert tests[k] in tests;
      FitsAlike(tests, x, a, b, total, names, k + 1);
      assert WantsTotalOne(tests[k]) ==> total;
      assert WantsNamesOne(tests[k]) ==> names;
      if tests[k].AnyOf? || tests[k].NoneOf? {
        FitsAnyAlike(tests[k].options, x, a, b, total, names, 0);
      }
    }
  }

  lemma FitsAnyAlike(options: seq<Tests>, x: Xml, a: Place, b: Place, total: bool, names: bool, k: nat)
    requires x.Element? && k <= |options| && AreAlike(a, b, total, names) && (forall o <- options :: (WantsTotal(o.all) ==> total) && (WantsNames(o.all) ==> names))
    ensures FitsAny(options, x, a, k) == FitsAny(options, x, b, k)
    decreases options, |options| - k
  { if k < |options| { FitsAlike(options[k].all, x, a, b, total, names, 0); FitsAnyAlike(options, x, a, b, total, names, k + 1); } }

  ghost predicate AreRightWants(steps: Selector, wants: Wants) {
    forall step <- steps :: (WantsTotal(step.tests) ==> wants.total) && (WantsNames(step.tests) ==> wants.names)
  }

  // The steps that hold for this element, and whether one of them is a last one.
  method Here(steps: Selector, n: uint32, x: Xml, place: Place, aboves: Flags, parent: Flags, before: Flags, previous: Flags, ghost p: Spot, wants: Wants)
    returns (flags: Flags, isFound: bool)
    requires IsSpot(p) && p.items[p.i] == x && AreRightWants(steps, wants) && AreAlike(place, PlaceOf(p.items, p.i, p.above.None?), wants.total, wants.names) && n as int == |steps|
    requires AreAbove(steps, aboves, p.above) && AreParent(steps, parent, p.above) && ArePrevious(steps, previous, p.items, p.i, p.above) && AreBefore(steps, before, p.items, p.i, p.above)
    ensures forall k: nat | k < |steps| :: Is(flags, k) == Holds(steps, k, p)
    ensures isFound == IsFound(steps, p)
  {
    flags, isFound := [], false;
    var all: array?<bool> := null;
    var a, b, c, d: uint32 := 0, 0, 0, 0;
    if n > 1 { a := Size(aboves); b := Size(parent); c := Size(previous); d := Size(before); }
    for k: uint32 := 0 to n
      invariant n > 1 ==> a as int == |aboves| && b as int == |parent| && c as int == |previous| && d as int == |before|
      invariant all == null ==> forall j: nat | j < k as int :: !Holds(steps, j, p)
      invariant all != null ==> fresh(all) && all.Length == |steps| && forall j: nat | j < |steps| :: all[j] == (j < k as int && Holds(steps, j, p))
      invariant isFound == exists j | 0 <= j < k as int :: steps[j].isLast && Holds(steps, j, p)
    {
      var step := steps[k];
      assert step in steps;
      var isLinked := match step.link
        case First => true
        case Within => 0 < k <= a && aboves[k - 1]
        case ChildOf => 0 < k <= b && parent[k - 1]
        case NextTo => 0 < k <= c && previous[k - 1]
        case After => 0 < k <= d && before[k - 1];
      assert isLinked == IsLinked(steps, k as int, p) by {
        if k > 0 {
          var j: nat := k as int - 1;
          match step.link
          case First =>
          case Within => assert isLinked == Is(aboves, j); assert HoldsAbove(steps, j, p) == Is(aboves, j);
          case ChildOf => assert isLinked == Is(parent, j);
          case NextTo => assert isLinked == Is(previous, j);
          case After => assert isLinked == Is(before, j); assert HoldsBefore(steps, j, p) == Is(before, j);
        }
      }
      if isLinked && Fits(step.tests, x, place) {
        FitsAlike(step.tests, x, place, PlaceOf(p.items, p.i, p.above.None?), wants.total, wants.names, 0);
        assert Holds(steps, k as int, p);
        if step.isLast { isFound := true; }
        if all == null { all := new bool[n]; for j: uint32 := 0 to n modifies all invariant forall q | 0 <= q < j as int :: !all[q] { all[j] := false; } }
        all[k] := true;
      } else {
        if isLinked { FitsAlike(step.tests, x, place, PlaceOf(p.items, p.i, p.above.None?), wants.total, wants.names, 0); }
        assert !Holds(steps, k as int, p);
      }
    }
    if all != null { flags := all[..]; }
  }

  // How many elements before each one have its name, and how many in all. In the order of their names, those with one name are next to each other. A table with hashes
  // would be faster for a few names, and slow for names that somebody made to have the same hash.
  method Ranks(items: seq<Xml>, n: uint32) returns (same: array<uint32>, all: array<uint32>)
    requires n as int == |items| <= Most
    ensures same.Length == |items| == all.Length && fresh(same) && fresh(all)
    ensures forall i | 0 <= i < |items| && items[i].Element? :: same[i] as int == Count(items, i, Some(items[i].name)) && all[i] as int == Count(items, |items|, Some(items[i].name))
  {
    same, all := new uint32[n], new uint32[n];
    var who := Elements(items, n);
    var sorted := Sort.Sorted(who, ByName(items));
    IsByName(items, who, sorted);
    var m := Size(sorted);
    var from: uint32 := 0;
    while from < m
      invariant from <= m && (0 < from < m ==> NameOf(items, sorted[from - 1]) != NameOf(items, sorted[from]))
      invariant forall k | 0 <= k < from as int :: AreRight(items, same[..], all[..], sorted[k])
      decreases m - from
    {
      var name := items[sorted[from]].name;
      var to := from + 1;
      while to < m && items[sorted[to]].name == name
        invariant from < to <= m && forall k | from <= k < to :: NameOf(items, sorted[k]) == name
      { to := to + 1; }
      RunIs(items, sorted, from as int, to as int, name);
      ghost var sameBefore, allBefore := same[..], all[..];
      for k: uint32 := from to to
        invariant forall j | 0 <= j < k as int :: AreRight(items, same[..], all[..], sorted[j])
      {
        ghost var a, b := same[..], all[..];
        same[sorted[k]], all[sorted[k]] := k - from, to - from;
        forall j | 0 <= j <= k as int ensures AreRight(items, same[..], all[..], sorted[j]) { if j < k as int { assert AreRight(items, a, b, sorted[j]) && sorted[j] != sorted[k]; } }
      }
      from := to;
    }
    forall i | 0 <= i < |items| && items[i].Element? ensures AreRight(items, same[..], all[..], i as uint32) { assert i as uint32 in multiset(who); assert i as uint32 in multiset(sorted); }
  }

  ghost predicate AreRight(items: seq<Xml>, same: seq<uint32>, all: seq<uint32>, i: uint32) {
    && i as int < |items| <= |same| && |items| <= |all| && items[i].Element?
    && same[i] as int == Count(items, i as int, Some(items[i].name)) && all[i] as int == Count(items, |items|, Some(items[i].name))
  }

  function NameOf(items: seq<Xml>, i: uint32): string { if i as int < |items| && items[i].Element? then items[i].name else "" }

  // By name, and those with the same name in the order of the page.
  function ByName(items: seq<Xml>): (uint32, uint32) -> bool {
    (a: uint32, b: uint32) => var x, y := NameOf(items, a), NameOf(items, b); if x == y then a <= b else Sort.TextLessOrEqual(x, y, 0)
  }

  method Elements(items: seq<Xml>, n: uint32) returns (r: seq<uint32>)
    requires n as int == |items|
    ensures AreElements(items, r)
  {
    var out := new uint32[n];
    var m: uint32 := 0;
    for i: uint32 := 0 to n
      invariant m <= i
      invariant forall k | 0 <= k < m as int :: out[k] < i && items[out[k]].Element?
      invariant forall j, k | 0 <= j < k < m as int :: out[j] < out[k]
      invariant forall j | 0 <= j < i && items[j].Element? :: exists k | 0 <= k < m as int :: out[k] == j
    {
      if items[i].Element? {
        ghost var before := out[..m];
        out[m] := i;
        m := m + 1;
        forall j | 0 <= j < i + 1 && items[j].Element? ensures exists k | 0 <= k < m as int :: out[k] == j {
          if j < i { var k :| 0 <= k < |before| && before[k] == j; assert out[k] == j; } else { assert out[m - 1] == j; }
        }
      }
    }
    r := out[..m];
    forall j | 0 <= j < n && items[j].Element? ensures j in r { var k :| 0 <= k < m as int && out[k] == j; assert r[k] == j; }
  }

  // All of them, each once.
  ghost predicate AreElements(items: seq<Xml>, who: seq<uint32>) {
    && (forall j | 0 <= j < |who| :: who[j] as int < |items| && items[who[j]].Element?)
    && (forall j, k | 0 <= j < k < |who| :: who[j] != who[k])
    && (forall i: uint32 | i as int < |items| && items[i].Element? :: i in who)
  }

  lemma IsByName(items: seq<Xml>, who: seq<uint32>, sorted: seq<uint32>)
    requires AreElements(items, who) && sorted == Sort.Sorted(who, ByName(items))
    ensures multiset(sorted) == multiset(who) && AreElements(items, sorted) && Sort.IsSorted(sorted, ByName(items))
  {
    var order := ByName(items);
    Sort.TextsIsTotalOrder();
    var texts := Sort.Texts();
    assert forall a, b :: texts(a, b) == Sort.TextLessOrEqual(a, b, 0);
    forall a, b, c | order(a, b) && order(b, c) ensures order(a, c) {
      var x, y, z := NameOf(items, a), NameOf(items, b), NameOf(items, c);
      assert texts(x, y) && texts(y, z) by { if x == y { assert texts(x, x) || texts(x, x); } if y == z { assert texts(z, z) || texts(z, z); } }
      assert texts(x, z);
      if x == z && x != y { Same(x, y); }
    }
    forall a, b ensures order(a, b) || order(b, a) { assert texts(NameOf(items, a), NameOf(items, b)) || texts(NameOf(items, b), NameOf(items, a)); }
    Sort.SortedIsSorted(who, order);
    Sort.SortedIsPermutation(who, order);
    forall i <- sorted ensures i in who { assert i in multiset(sorted); }
    forall i <- who ensures i in sorted { assert i in multiset(who); }
    forall j, k | 0 <= j < k < |sorted| ensures sorted[j] != sorted[k] {
      if sorted[j] == sorted[k] { Twice(sorted, j, k); Once(who, sorted[j]); }
    }
    forall j | 0 <= j < |sorted| ensures sorted[j] as int < |items| && items[sorted[j]].Element? { assert sorted[j] in sorted; var k :| 0 <= k < |who| && who[k] == sorted[j]; }
    forall i: uint32 | i as int < |items| && items[i].Element? ensures i in sorted { assert i in who; }
  }

  lemma Same(a: string, b: string, i: nat := 0)
    requires i <= |a| && i <= |b| && a[..i] == b[..i] && Sort.TextLessOrEqual(a, b, i) && Sort.TextLessOrEqual(b, a, i)
    ensures a == b
    decreases |a| - i
  { if i < |a| && i < |b| { assert a[i] == b[i]; assert a[..i + 1] == a[..i] + [a[i]] && b[..i + 1] == b[..i] + [b[i]]; Same(a, b, i + 1); } }

  lemma Twice(s: seq<uint32>, j: nat, k: nat)
    requires j < k < |s| && s[j] == s[k]
    ensures multiset(s)[s[j]] >= 2
  { assert s == s[..k] + [s[k]] + s[k + 1..]; assert s[..k][j] == s[j]; assert s[j] in s[..k]; assert multiset(s[..k])[s[j]] >= 1; }

  lemma Once(s: seq<uint32>, x: uint32)
    requires forall j, k | 0 <= j < k < |s| :: s[j] != s[k]
    ensures multiset(s)[x] <= 1
  {
    if s != [] {
      var n := |s| - 1;
      assert s == s[..n] + [s[n]];
      Once(s[..n], x);
      if s[n] == x && x in multiset(s[..n]) { var j :| 0 <= j < n && s[..n][j] == x; assert s[j] == s[n]; }
    }
  }

  // Of a run with one name, the k-th has k before it.
  lemma RunIs(items: seq<Xml>, sorted: seq<uint32>, from: nat, to: nat, name: string)
    requires AreElements(items, sorted) && |items| <= Most && Sort.IsSorted(sorted, ByName(items)) && from < to <= |sorted|
    requires forall k | from <= k < to :: NameOf(items, sorted[k]) == name
    requires from > 0 ==> NameOf(items, sorted[from - 1]) != name
    requires to < |sorted| ==> NameOf(items, sorted[to]) != name
    ensures forall k | from <= k < to :: Count(items, sorted[k] as int, Some(name)) == k - from
    ensures Count(items, |items|, Some(name)) == to - from
  {
    forall k | 0 <= k < |sorted| && NameOf(items, sorted[k]) == name ensures from <= k < to {
      if k < from { Between(items, sorted, k, from - 1, from); }
      if k >= to { Between(items, sorted, from, to, k); }
    }
    forall k | from <= k < to ensures Count(items, sorted[k] as int, Some(name)) == k - from { RunBefore(items, sorted, from, to, name, k, sorted[k] as int); }
    RunBefore(items, sorted, from, to, name, to, |items|);
  }

  lemma {:isolate_assertions} RunBefore(items: seq<Xml>, sorted: seq<uint32>, from: nat, to: nat, name: string, k: nat, end: nat)
    requires AreElements(items, sorted) && |items| <= Most && Sort.IsSorted(sorted, ByName(items)) && from <= k <= to <= |sorted| && end <= |items|
    requires forall j | 0 <= j < |sorted| :: NameOf(items, sorted[j]) == name <==> from <= j < to
    requires if k < to then end == sorted[k] as int else end == |items|
    ensures Count(items, end, Some(name)) == k - from
  {
    var some := sorted[from..k];
    forall i: uint32 | (i as int) < end && items[i].Element? && items[i].name == name ensures i in some {
      var j :| 0 <= j < |sorted| && sorted[j] == i;
      assert NameOf(items, sorted[j]) == name;
      if k <= j { assert k < to && ByName(items)(sorted[k], sorted[j]) by { if j == k {} } assert false; }
      assert some[j - from] == i;
    }
    forall j | 0 <= j < |some| ensures (some[j] as int) < end && items[some[j]].Element? && items[some[j]].name == name {
      assert some[j] == sorted[from + j] && NameOf(items, sorted[from + j]) == name;
      if k < to { assert ByName(items)(sorted[from + j], sorted[k]) && NameOf(items, sorted[k]) == name && sorted[from + j] != sorted[k]; }
    }
    CountIs(items, end, name, some);
  }

  // Of two equal names in the order, all between them are the same.
  lemma Between(items: seq<Xml>, sorted: seq<uint32>, i: nat, j: nat, k: nat)
    requires i <= j <= k < |sorted| && Sort.IsSorted(sorted, ByName(items)) && NameOf(items, sorted[i]) == NameOf(items, sorted[k])
    ensures NameOf(items, sorted[j]) == NameOf(items, sorted[i])
  {
    var a, b := NameOf(items, sorted[i]), NameOf(items, sorted[j]);
    if a != b { assert ByName(items)(sorted[i], sorted[j]) && ByName(items)(sorted[j], sorted[k]); Same(a, b); }
  }

  // `some` are those of the first `end` with this name, each once.
  lemma {:isolate_assertions} CountIs(items: seq<Xml>, end: nat, name: string, some: seq<uint32>)
    requires end <= |items| && |items| <= Most
    requires forall j, k | 0 <= j < k < |some| :: some[j] != some[k]
    requires forall j | 0 <= j < |some| :: (some[j] as int) < end && items[some[j]].Element? && items[some[j]].name == name
    requires forall i: uint32 | (i as int) < end && items[i].Element? && items[i].name == name :: i in some
    ensures Count(items, end, Some(name)) == |some|
    decreases end
  {
    if end == 0 { if some != [] { assert (some[0] as int) < 0; } return; }
    var last := (end - 1) as uint32;
    if last in some {
      var j :| 0 <= j < |some| && some[j] == last;
      var rest := some[..j] + some[j + 1..];
      assert forall k | 0 <= k < |rest| :: rest[k] == some[if k < j then k else k + 1];
      forall i: uint32 | (i as int) < end - 1 && items[i].Element? && items[i].name == name ensures i in rest { var k :| 0 <= k < |some| && some[k] == i; assert rest[if k < j then k else k - 1] == i; }
      CountIs(items, end - 1, name, rest);
    } else {
      forall k | 0 <= k < |some| ensures (some[k] as int) < end - 1 { assert some[k] in some; }
      CountIs(items, end - 1, name, some);
    }
  }

  // Puts what is found into `out`; with isOne, no more than the first.
  method {:isolate_assertions} Scan(steps: Selector, n: uint32, items: seq<Xml>, ghost above: Option<Spot>, isRoot: bool, aboves: Flags, parent: Flags, wants: Wants, out: Buffer<Xml>, isOne: bool)
    returns (isDone: bool)
    requires out.Valid() && (above.Some? ==> IsSpot(above.value)) && isRoot == above.None? && n as int == |steps|
    requires AreAbove(steps, aboves, above) && AreParent(steps, parent, above) && AreRightWants(steps, wants)
    modifies out, out.Own()
    ensures out.Valid() && fresh(out.Own() - old(out.Own()))
    ensures !isDone ==> out.all == old(out.all) + Found(steps, items, above, 0) && (isOne ==> out.all == old(out.all))
    ensures isDone ==> isOne && Found(steps, items, above, 0) != [] && out.all == old(out.all) + [Found(steps, items, above, 0)[0]]
    decreases items, 0
  {
    var m := Size(items);
    var total: uint32 := 0;
    if wants.total {
      for i: uint32 := 0 to m
        invariant total as int == Count(items, i as int, None)
      { if items[i].Element? { total := total + 1; } }
    }
    var same: seq<uint32>, all: seq<uint32> := [], [];
    if wants.names {
      var some, whole := Ranks(items, m);
      same, all := some[..], whole[..];
    }
    var index: uint32 := 0;
    var before: Flags, previous: Flags := [], [];
    ghost var goal := Found(steps, items, above, 0);
    for i: uint32 := 0 to m
      invariant index as int == Count(items, i as int, None)
      invariant out.Valid() && fresh(out.Own() - old(out.Own()))
      invariant isOne ==> out.all == old(out.all) && goal == Found(steps, items, above, i as int)
      invariant old(out.all) + goal == out.all + Found(steps, items, above, i as int)
      invariant AreBefore(steps, before, items, i as int, above) && ArePrevious(steps, previous, items, i as int, above)
    {
      var x := items[i];
      if x.Element? {
        ghost var p := Spot(items, i as int, above);
        var place := Place(index, total, if wants.names then same[i] else 0, if wants.names then all[i] else 0, isRoot);
        assert Number(Count(items, i as int, None)) == index && (wants.total ==> Number(Count(items, |items|, None)) == total);
        assert wants.names ==> Number(Count(items, i as int, Some(x.name))) == same[i] && Number(Count(items, |items|, Some(x.name))) == all[i];
        assert AreAlike(place, PlaceOf(items, i as int, above.None?), wants.total, wants.names);
        var here, isFound := Here(steps, n, x, place, aboves, parent, before, previous, p, wants);
        ghost var inside := Found(steps, x.children, Some(p), 0);
        ghost var later := Found(steps, items, above, i as int + 1);
        assert Found(steps, items, above, i as int) == (if isFound then [x] else []) + inside + later;
        if isFound {
          out.Put(x);
          if isOne { assert goal[0] == x; return true; }
        }
        ghost var sofar := out.all;
        if x.children != [] {
          var nearer := Either(aboves, here);
          isDone := Scan(steps, n, x.children, Some(p), false, nearer, here, wants, out, isOne);
          if isDone { assert goal == inside + later; return; }
        }
        assert out.all == sofar + inside;
        before := Either(before, here);
        previous := here;
        index := index + 1;
      }
    }
    isDone := false;
  }

  // All that a selector finds in x, x too, in the order of the page.
  function Search(steps: Selector, x: Xml): seq<Xml> { Found(steps, [x], None, 0) }
  by method {
    var all := Searched(steps, x, false);
    return all;
  }

  // The first of them, when there is one.
  function SearchOne(steps: Selector, x: Xml): Option<Xml> { var all := Found(steps, [x], None, 0); if all == [] then None else Some(all[0]) }
  by method {
    var all := Searched(steps, x, true);
    if all == [] { return None; }
    return Some(all[0]);
  }

  method Searched(steps: Selector, x: Xml, isOne: bool) returns (r: seq<Xml>)
    ensures !isOne ==> r == Found(steps, [x], None, 0)
    ensures isOne ==> r == (if Found(steps, [x], None, 0) == [] then [] else [Found(steps, [x], None, 0)[0]])
  {
    var out := new Buffer<Xml>();
    var n := Size(steps);
    var total, names := false, false;
    for k: uint32 := 0 to n
      invariant forall j | 0 <= j < k as int :: (WantsTotal(steps[j].tests) ==> total) && (WantsNames(steps[j].tests) ==> names)
    { total, names := total || WantsTotal(steps[k].tests), names || WantsNames(steps[k].tests); }
    var isDone := Scan(steps, n, [x], None, true, [], [], Wants(total, names), out, isOne);
    if isOne && !isDone { return []; }
    r := out.Contents();
  }

  // ---------------------------------------------------------------- reading

  type Got<T> = Result<(T, nat), string>

  // Longer than anyone writes, and :not(...) in :not(...) so often.
  const MostText: nat := 1000
  const MostNested: nat := 10

  function Read(text: string): Result<Selector, string> {
    if |text| > MostText then Failure("a selector has more than 1,000 characters") else StepsAt(text, Gap(text, 0), First, [])
  }

  function Expected(text: string, i: nat, what: string): string {
    "the selector \"" + Plain.Printable(text) + "\" has something else than " + what + (if i >= |text| then " at its end" else " at character " + Format.Int(i + 1))
  }

  function Gap(text: string, i: nat): (r: nat)
    requires i <= |text|
    ensures i <= r <= |text|
    decreases |text| - i
  { if i < |text| && IsSpace(text[i]) then Gap(text, i + 1) else i }

  function StepsAt(text: string, i: nat, link: Link, done: seq<Step>): Result<Selector, string>
    requires i <= |text| && IsSelector(done) && (done == [] ==> link == First)
    decreases |text| - i
  {
    var (tests, end) :- TestsAt(text, i, 0);
    var k := Gap(text, end);
    if k == |text| then Success(done + [Step(link, tests, true)])
    else if text[k] == ',' then StepsAt(text, Gap(text, k + 1), First, done + [Step(link, tests, true)])
    else if text[k] == '>' then StepsAt(text, Gap(text, k + 1), ChildOf, done + [Step(link, tests, false)])
    else if text[k] == '+' then StepsAt(text, Gap(text, k + 1), NextTo, done + [Step(link, tests, false)])
    else if text[k] == '~' then StepsAt(text, Gap(text, k + 1), After, done + [Step(link, tests, false)])
    else if k > end then StepsAt(text, k, Within, done + [Step(link, tests, false)])
    else Failure(Expected(text, k, "a space, a comma, > + or ~"))
  }

  // What one element has to be: a name, or *, and tests after it.
  function TestsAt(text: string, i: nat, depth: nat): (r: Got<seq<Test>>)
    requires i <= |text|
    ensures r.Success? ==> i < r.value.1 <= |text|
    decreases |text| - i, 1
  {
    if i < |text| && text[i] == '*' then MoreTests(text, i + 1, depth, [])
    else if IsStart(text, i) then
      var (name, end) :- NameAt(text, i);
      MoreTests(text, end, depth, [Name(Plain.ToLowerAscii(name), name)])
    else
      var (tests, end) :- MoreTests(text, i, depth, []);
      if end == i then Failure(Expected(text, i, "the name of an element, #, ., [ or :")) else Success((tests, end))
  }

  function MoreTests(text: string, i: nat, depth: nat, done: seq<Test>): (r: Got<seq<Test>>)
    requires i <= |text|
    ensures r.Success? ==> i <= r.value.1 <= |text|
    decreases |text| - i, 0
  {
    if i == |text| then Success((done, i))
    else match text[i]
      case '#' =>
        var (name, end) :- NameAt(text, i + 1);
        MoreTests(text, end, depth, done + [Attribute("id", "id", Equal, name, false)])
      case '.' =>
        var (name, end) :- NameAt(text, i + 1);
        MoreTests(text, end, depth, done + [Class(name)])
      case '[' =>
        var (test, end) :- AttributeAt(text, Gap(text, i + 1));
        MoreTests(text, end, depth, done + [test])
      case ':' =>
        var (tests, end) :- KindAt(text, i + 1, depth);
        MoreTests(text, end, depth, done + tests)
      case _ => Success((done, i))
  }

  // ---------------------------------------------------------------- names and texts

  predicate IsNameChar(c: char) { 'a' <= c <= 'z' || 'A' <= c <= 'Z' || '0' <= c <= '9' || c == '-' || c == '_' || c >= '\U{80}' }

  // Whether a name starts here: not with a digit.
  predicate IsStart(text: string, i: nat) {
    i < |text| && (text[i] == '\\' || (IsNameChar(text[i]) && !('0' <= text[i] <= '9') && (text[i] == '-' ==> i + 1 < |text| && (text[i + 1] == '\\' || (IsNameChar(text[i + 1]) && !('0' <= text[i + 1] <= '9'))))))
  }

  function NameAt(text: string, i: nat): (r: Got<string>)
    requires i <= |text|
    ensures r.Success? ==> i < r.value.1 <= |text|
  { if IsStart(text, i) then var (name, end) := NameFrom(text, i, ""); if end == i then Failure(Expected(text, i, "a name")) else Success((name, end)) else Failure(Expected(text, i, "a name")) }

  function NameFrom(text: string, i: nat, done: string): (r: (string, nat))
    requires i <= |text|
    ensures i <= r.1 <= |text|
    decreases |text| - i
  {
    if i == |text| then (done, i)
    else if IsNameChar(text[i]) then NameFrom(text, i + 1, done + [text[i]])
    else if text[i] == '\\' && i + 1 < |text| && text[i + 1] != '\n' then var (c, end) := EscapedAt(text, i + 1); NameFrom(text, end, done + [c])
    else (done, i)
  }

  // After \: up to six hexadecimal digits and a space, or the character itself.
  function EscapedAt(text: string, i: nat): (r: (char, nat))
    requires i < |text|
    ensures i < r.1 <= |text|
  {
    if Url.HexValue(text[i]).None? then (text[i], i + 1)
    else
      var (code, end) := HexAt(text, i, 0, 0);
      (if code == 0 || code >= 0x11_0000 || 0xD800 <= code < 0xE000 then '\U{FFFD}' else code as char, if end < |text| && IsSpace(text[end]) then end + 1 else end)
  }

  function HexAt(text: string, i: nat, code: nat, digits: nat): (r: (nat, nat))
    requires i <= |text| && digits <= 6
    ensures i <= r.1 <= |text| && (digits < 6 && i < |text| && Url.HexValue(text[i]).Some? ==> i < r.1)
    decreases 6 - digits
  { if digits == 6 || i == |text| || Url.HexValue(text[i]).None? then (code, i) else HexAt(text, i + 1, code * 16 + Url.HexValue(text[i]).value, digits + 1) }

  // Up to the same quote.
  function QuotedAt(text: string, i: nat, quote: char, done: string): (r: Got<string>)
    requires i <= |text|
    ensures r.Success? ==> i < r.value.1 <= |text|
    decreases |text| - i
  {
    if i == |text| || text[i] == '\n' then Failure(Expected(text, i, "the end of a text, " + [quote]))
    else if text[i] == quote then Success((done, i + 1))
    else if text[i] == '\\' && i + 1 < |text| then (if text[i + 1] == '\n' then QuotedAt(text, i + 2, quote, done) else var (c, end) := EscapedAt(text, i + 1); QuotedAt(text, end, quote, done + [c]))
    else QuotedAt(text, i + 1, quote, done + [text[i]])
  }

  // [name], [name=value] and the like, after [.
  function AttributeAt(text: string, i: nat): (r: Got<Test>)
    requires i <= |text|
    ensures r.Success? ==> i < r.value.1 <= |text|
  {
    var (written, end) :- NameAt(text, i);
    var name := Plain.ToLowerAscii(written);
    var k := Gap(text, end);
    if k < |text| && text[k] == ']' then Success((Attribute(name, written, IsThere, "", false), k + 1))
    else
      var (how, after) :- HowAt(text, k);
      var j := Gap(text, after);
      var (value, last) :- if j < |text| && (text[j] == '"' || text[j] == '\'') then QuotedAt(text, j + 1, text[j], "") else NameAt(text, j);
      var m := Gap(text, last);
      var isAnyCase := m < |text| && (text[m] == 'i' || text[m] == 'I');
      var close := if m < |text| && (isAnyCase || text[m] == 's' || text[m] == 'S') then Gap(text, m + 1) else m;
      if close < |text| && text[close] == ']' then Success((Attribute(name, written, how, value, isAnyCase || (close == m && IsAnyCase(name))), close + 1)) else Failure(Expected(text, close, "]"))
  }

  // The standard compares the values of these in any case, unless there is an s: [type=TEXT] is [type=text].
  predicate IsAnyCase(name: string) { name in AnyCase }

  const AnyCase := ["accept", "accept-charset", "align", "alink", "axis", "bgcolor", "charset", "checked", "clear", "codetype", "color", "compact", "declare", "defer", "dir", "direction", "disabled", "enctype", "face", "frame",
                    "hreflang", "http-equiv", "lang", "language", "link", "media", "method", "multiple", "nohref", "noresize", "noshade", "nowrap", "readonly", "rel", "rev", "rules", "scope", "scrolling", "selected", "shape",
                    "target", "text", "type", "valign", "valuetype", "vlink"]

  function HowAt(text: string, i: nat): (r: Got<How>)
    requires i <= |text|
    ensures r.Success? ==> i < r.value.1 <= |text|
  {
    if i < |text| && text[i] == '=' then Success((Equal, i + 1))
    else if i + 1 < |text| && text[i + 1] == '=' && text[i] in "~|^$*" then
      Success((match text[i] case '~' => Word case '|' => Language case '^' => Start case '$' => End case _ => Part, i + 2))
    else Failure(Expected(text, i, "] or ="))
  }

  // ---------------------------------------------------------------- :first-child and the like

  function KindAt(text: string, i: nat, depth: nat): (r: Got<seq<Test>>)
    requires i <= |text|
    ensures r.Success? ==> i < r.value.1 <= |text|
    decreases |text| - i, 0
  {
    var (written, end) :- NameAt(text, i);
    var name := Plain.ToLowerAscii(written);
    if end < |text| && text[end] == '(' then
      var start := Gap(text, end + 1);
      if name == "not" || name == "is" || name == "where" then
        var _ :- if depth < MostNested then Success(true) else Failure("a selector has more than 10 of :not and :is in each other");
        var (options, close) :- OptionsAt(text, start, depth + 1, []);
        Success(([if name == "not" then NoneOf(options) else AnyOf(options)], close))
      else
        var kind := match name
          case "nth-child" => Some((false, false)) case "nth-last-child" => Some((false, true)) case "nth-of-type" => Some((true, false)) case "nth-last-of-type" => Some((true, true)) case _ => None;
        var close := Plain.Find(text, ")", start);
        if kind.None? then Failure(Unknown(text, name))
        else if close.None? then Failure(Expected(text, |text|, ")"))
        else match NumbersOf(Plain.ToLowerAscii(Plain.Trim(text[start..close.value])))
          case None => Failure(Expected(text, start, "a number, odd, even or 2n+1"))
          case Some((every, first)) => Success(([Nth(every, first, kind.value.0, kind.value.1)], close.value + 1))
    else
      var tests := match name
        case "first-child" => [Nth(0, 1, false, false)]
        case "last-child" => [Nth(0, 1, false, true)]
        case "only-child" => [Nth(0, 1, false, false), Nth(0, 1, false, true)]
        case "first-of-type" => [Nth(0, 1, true, false)]
        case "last-of-type" => [Nth(0, 1, true, true)]
        case "only-of-type" => [Nth(0, 1, true, false), Nth(0, 1, true, true)]
        case "empty" => [Empty]
        case "root" => [Root]
        case _ => [];
      if tests == [] then Failure(Unknown(text, name)) else Success((tests, end))
  }

  function Unknown(text: string, name: string): string { "the selector \"" + Plain.Printable(text) + "\" has :" + Plain.Printable(name) + ", which is not known here" }

  // Tests with commas between them, up to ).
  function OptionsAt(text: string, i: nat, depth: nat, done: seq<Tests>): (r: Got<seq<Tests>>)
    requires i <= |text|
    ensures r.Success? ==> i < r.value.1 <= |text|
    decreases |text| - i, 2
  {
    var (tests, end) :- TestsAt(text, i, depth);
    var k := Gap(text, end);
    if k < |text| && text[k] == ')' then Success((done + [Tests(tests)], k + 1))
    else if k < |text| && text[k] == ',' then OptionsAt(text, Gap(text, k + 1), depth, done + [Tests(tests)])
    else Failure(Expected(text, k, "a comma or )"))
  }

  // "2n+1" is (2, 1), "odd" too, and "3" is (0, 3).
  function NumbersOf(s: string): Option<(int, int)> {
    if s == "odd" then Some((2, 1))
    else if s == "even" then Some((2, 0))
    else match Plain.IndexOf(s, 'n')
      case None => (match WholeOf(s) case Some(first) => Some((0, first)) case None => None)
      case Some(at) =>
        var every := match s[..at] case "" => Some(1) case "+" => Some(1) case "-" => Some(-1) case number => WholeOf(number);
        var rest := Plain.Trim(s[at + 1..]);
        if every.None? then None
        else if rest == "" then Some((every.value, 0))
        else if rest[0] != '+' && rest[0] != '-' then None
        else match WholeOf(Plain.Trim(rest[1..]))
          case Some(first) => if rest[1..] != "" && Plain.Trim(rest[1..]) != "" && Parse.IsDigit(Plain.Trim(rest[1..])[0]) then Some((every.value, if rest[0] == '-' then -first else first)) else None
          case None => None
  }

  // Up to nine digits, and + or - before them.
  function WholeOf(s: string): Option<int> {
    var number := if |s| > 1 && s[0] == '+' && Parse.IsDigit(s[1]) then s[1..] else s;
    if |number| > 10 then None else match Parse.Int(number) case Success(n) => Some(n) case Failure(_) => None
  }
}
