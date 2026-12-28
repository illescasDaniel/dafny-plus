// Plus.Sort: stable sorting, binary search, grouping and removing duplicates. Pure and verified.
//
// An order is a function `lessOrEqual`. Everything is proved for total orders (IsTotalOrder), where two
// different values may be equally large, such as two people of the same age.
module Plus.Sort {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Buffers

  // ---------------------------------------------------------------- orders

  ghost predicate IsTotalOrder<T(!new)>(lessOrEqual: (T, T) -> bool) {
    && (forall a, b :: lessOrEqual(a, b) || lessOrEqual(b, a))
    && (forall a, b, c :: lessOrEqual(a, b) && lessOrEqual(b, c) ==> lessOrEqual(a, c))
  }

  ghost predicate IsSorted<T>(s: seq<T>, lessOrEqual: (T, T) -> bool) {
    forall i, j | 0 <= i < j < |s| :: lessOrEqual(s[i], s[j])
  }

  // Smallest number first.
  function Numbers(): (int, int) -> bool {
    (a: int, b: int) => a <= b
  }

  // Character by character, by code point: "B" < "a" < "ab" < "b" < "ñ".
  function Texts(): (string, string) -> bool {
    (a: string, b: string) => TextLessOrEqual(a, b, 0)
  }

  // Compares a[i..] with b[i..].
  predicate TextLessOrEqual(a: string, b: string, i: nat)
    requires i <= |a| && i <= |b|
    decreases |a| - i
  {
    if i == |a| then true
    else if i == |b| then false
    else if a[i] != b[i] then a[i] < b[i]
    else TextLessOrEqual(a, b, i + 1)
  } by method {
    var ofA := Size(a);
    var ofB := Size(b);
    var at := i as uint32;
    while at < ofA && at < ofB
      invariant i <= at as int <= |a| && at <= ofB
      invariant TextLessOrEqual(a, b, i) == TextLessOrEqual(a, b, at as nat)
    {
      if a[at] != b[at] { return a[at] < b[at]; }
      at := at + 1;
    }
    return at == ofA;
  }

  // Largest first.
  function Descending<T>(lessOrEqual: (T, T) -> bool): (T, T) -> bool {
    (a: T, b: T) => lessOrEqual(b, a)
  }

  // By a part of each value: OnKey((p: Person) => p.age, Numbers()).
  function OnKey<T, K>(key: T -> K, lessOrEqual: (K, K) -> bool): (T, T) -> bool {
    (a: T, b: T) => lessOrEqual(key(a), key(b))
  }

  // ---------------------------------------------------------------- sorting

  // Two sorted sequences as one. Of equal elements, those of `a` come first.
  function Merge<T>(a: seq<T>, b: seq<T>, lessOrEqual: (T, T) -> bool): (r: seq<T>)
    ensures |r| == |a| + |b|
  {
    if |a| == 0 then b
    else if |b| == 0 then a
    else if lessOrEqual(a[0], b[0]) then [a[0]] + Merge(a[1..], b, lessOrEqual)
    else [b[0]] + Merge(a, b[1..], lessOrEqual)
  } by method {
    if |a| == 0 { return b; }
    if |b| == 0 { return a; }
    var out := new T[|a| + |b|](_ => a[0]);
    var ofA := Size(a);
    var ofB := Size(b);
    var i: uint32, j: uint32 := 0, 0;
    ghost var done: seq<T> := [];
    ghost var whole := Merge(a, b, lessOrEqual);
    assert a[0..] == a && b[0..] == b;
    while i < ofA && j < ofB
      invariant i <= ofA && j <= ofB
      invariant |done| == i as nat + j as nat && forall k | 0 <= k < i as nat + j as nat :: out[k] == done[k]
      invariant whole == done + Merge(a[i..], b[j..], lessOrEqual)
      decreases |a| + |b| - i as nat - j as nat
    {
      assert a[i..][1..] == a[i + 1..] && b[j..][1..] == b[j + 1..];
      if lessOrEqual(a[i], b[j]) {
        out[i + j] := a[i];
        assert whole == (done + [a[i]]) + Merge(a[i + 1..], b[j..], lessOrEqual);
        done := done + [a[i]];
        i := i + 1;
      } else {
        out[i + j] := b[j];
        assert whole == (done + [b[j]]) + Merge(a[i..], b[j + 1..], lessOrEqual);
        done := done + [b[j]];
        j := j + 1;
      }
    }
    assert out[..i + j] == done;
    return out[..i + j] + (if i < ofA then a[i..] else b[j..]);
  }

  // `s` in order (merge sort). Equal elements keep their order in `s`.
  // Proved in: SortedIsSorted, SortedIsPermutation, SortedIsStable.
  function Sorted<T>(s: seq<T>, lessOrEqual: (T, T) -> bool): (r: seq<T>)
    ensures |r| == |s|
  {
    if |s| <= 1 then s
    else
      var middle := |s| / 2;
      Merge(Sorted(s[..middle], lessOrEqual), Sorted(s[middle..], lessOrEqual), lessOrEqual)
  }

  // ---------------------------------------------------------------- searching

  // Between `low` and `high`, the position of the first element for which `before` does not hold,
  // when it holds for a first part of `s` and for nothing after it.
  function {:tailrecursion} PartitionPoint<T>(s: seq<T>, before: T -> bool, low: nat, high: nat): (r: nat)
    requires low <= high <= |s|
    ensures low <= r <= high
    ensures (forall i, j | low <= i < j < high && before(s[j]) :: before(s[i])) ==>
              && (forall i | low <= i < r :: before(s[i]))
              && (forall i | r <= i < high :: !before(s[i]))
    decreases high - low
  {
    if low == high then low
    else
      var middle := (low + high) / 2;
      if before(s[middle]) then PartitionPoint(s, before, middle + 1, high)
      else PartitionPoint(s, before, low, middle)
  }

  // Where to insert `x` in a sorted sequence to keep it sorted, before its equals.
  function LowerBound<T>(s: seq<T>, x: T, lessOrEqual: (T, T) -> bool): (i: nat)
    ensures i <= |s|
  {
    PartitionPoint(s, y => !lessOrEqual(x, y), 0, |s|)
  }

  // The position of the first element equal to `x` in a sorted sequence, by binary search.
  // Proved in FindIsCorrect.
  function Find<T>(s: seq<T>, x: T, lessOrEqual: (T, T) -> bool): (r: Option<nat>)
    ensures r.Some? ==> r.value < |s| && lessOrEqual(x, s[r.value]) && lessOrEqual(s[r.value], x)
  {
    var i := LowerBound(s, x, lessOrEqual);
    if i < |s| && lessOrEqual(x, s[i]) && lessOrEqual(s[i], x) then Some(i) else None
  }

  // ---------------------------------------------------------------- duplicates and groups

  // The elements that are not a repetition of an earlier one, in order: Distinct([3, 1, 3]) == [3, 1].
  function Distinct<T(==)>(s: seq<T>): (r: seq<T>)
    ensures |r| <= |s|
    ensures (forall x <- r :: x in s) && (forall x <- s :: x in r)
    ensures forall i, j | 0 <= i < j < |r| :: r[i] != r[j]
  {
    if |s| == 0 then []
    else
      var init, last := s[..|s| - 1], s[|s| - 1];
      assert s == init + [last];
      Distinct(init) + (if last in init then [] else [last])
  } by method {
    if |s| == 0 { return []; }
    var out := new T[|s|](_ => s[0]);
    var k := 0;
    var seen: set<T> := {};
    ghost var done: seq<T> := [];
    for i := 0 to |s|
      invariant k <= i && |done| == k && forall j | 0 <= j < k :: out[j] == done[j]
      invariant (forall x <- seen :: x in s[..i]) && (forall x <- s[..i] :: x in seen)
      invariant done == Distinct(s[..i])
    {
      assert s[..i + 1][..i] == s[..i] && s[..i + 1] == s[..i] + [s[i]];
      if s[i] !in seen {
        out[k] := s[i];
        done := done + [s[i]];
        k := k + 1;
        seen := seen + {s[i]};
      }
    }
    assert s[..|s|] == s;
    assert out[..k] == done;
    return out[..k];
  }

  // The elements for which `keep` holds, in order.
  function Where<T>(s: seq<T>, keep: T -> bool): (r: seq<T>)
    ensures |r| <= |s|
    ensures forall x <- r :: keep(x) && x in s
  {
    if |s| == 0 then []
    else
      var init, last := s[..|s| - 1], s[|s| - 1];
      Where(init, keep) + (if keep(last) then [last] else [])
  } by method {
    if |s| == 0 { return []; }
    var out := new T[|s|](_ => s[0]);
    var k := 0;
    ghost var done: seq<T> := [];
    for i := 0 to |s|
      invariant k <= i && |done| == k && forall j | 0 <= j < k :: out[j] == done[j]
      invariant done == Where(s[..i], keep)
    {
      assert s[..i + 1][..i] == s[..i];
      if keep(s[i]) {
        out[k] := s[i];
        done := done + [s[i]];
        k := k + 1;
      }
    }
    assert s[..|s|] == s;
    assert out[..k] == done;
    return out[..k];
  }

  // The elements by key; each group keeps the order of `s`. Proved in GroupsAreCorrect.
  // A map has no order of its own: use Distinct on the keys, or sort them, to list the groups.
  function Groups<T, K(==)>(s: seq<T>, key: T -> K): (groups: map<K, seq<T>>)
    ensures (forall x <- s :: key(x) in groups) && (forall k <- groups :: exists x <- s :: key(x) == k)
  {
    if |s| == 0 then map[]
    else
      var init, last := s[..|s| - 1], s[|s| - 1];
      assert s == init + [last];
      AddToGroup(Groups(init, key), key(last), last)
  } by method {
    groups := map[];
    for i := 0 to |s|
      invariant groups == Groups(s[..i], key)
    {
      assert s[..i + 1][..i] == s[..i];
      groups := AddToGroup(groups, key(s[i]), s[i]);
    }
    assert s[..|s|] == s;
  }

  function AddToGroup<T, K(==)>(groups: map<K, seq<T>>, k: K, x: T): map<K, seq<T>> {
    groups[k := (if k in groups then groups[k] else []) + [x]]
  }

  // ---------------------------------------------------------------- lemmas: orders

  lemma NumbersIsTotalOrder()
    ensures IsTotalOrder(Numbers())
  {}

  lemma DescendingIsTotalOrder<T(!new)>(lessOrEqual: (T, T) -> bool)
    requires IsTotalOrder(lessOrEqual)
    ensures IsTotalOrder(Descending(lessOrEqual))
  {}

  lemma OnKeyIsTotalOrder<T(!new), K(!new)>(key: T -> K, lessOrEqual: (K, K) -> bool)
    requires IsTotalOrder(lessOrEqual)
    ensures IsTotalOrder(OnKey(key, lessOrEqual))
  {}

  lemma TextsIsTotalOrder()
    ensures IsTotalOrder(Texts())
  {
    forall a: string, b: string
      ensures Texts()(a, b) || Texts()(b, a)
    {
      TextTotal(a, b, 0);
    }
    forall a: string, b: string, c: string | Texts()(a, b) && Texts()(b, c)
      ensures Texts()(a, c)
    {
      TextTransitive(a, b, c, 0);
    }
  }

  lemma TextTotal(a: string, b: string, i: nat)
    requires i <= |a| && i <= |b|
    ensures TextLessOrEqual(a, b, i) || TextLessOrEqual(b, a, i)
    decreases |a| - i
  {
    if i < |a| && i < |b| && a[i] == b[i] {
      TextTotal(a, b, i + 1);
    }
  }

  lemma TextTransitive(a: string, b: string, c: string, i: nat)
    requires i <= |a| && i <= |b| && i <= |c|
    requires TextLessOrEqual(a, b, i) && TextLessOrEqual(b, c, i)
    ensures TextLessOrEqual(a, c, i)
    decreases |a| - i
  {
    if i < |a| && i < |b| && i < |c| && a[i] == b[i] == c[i] {
      TextTransitive(a, b, c, i + 1);
    }
  }

  // ---------------------------------------------------------------- lemmas: sorting

  lemma MergeIsPermutation<T>(a: seq<T>, b: seq<T>, lessOrEqual: (T, T) -> bool)
    ensures multiset(Merge(a, b, lessOrEqual)) == multiset(a) + multiset(b)
  {
    if |a| > 0 && |b| > 0 {
      if lessOrEqual(a[0], b[0]) {
        MergeIsPermutation(a[1..], b, lessOrEqual);
        assert a == [a[0]] + a[1..];
      } else {
        MergeIsPermutation(a, b[1..], lessOrEqual);
        assert b == [b[0]] + b[1..];
      }
    }
  }

  // Sorting neither adds, loses nor repeats elements.
  lemma SortedIsPermutation<T>(s: seq<T>, lessOrEqual: (T, T) -> bool)
    ensures multiset(Sorted(s, lessOrEqual)) == multiset(s)
  {
    if |s| > 1 {
      var middle := |s| / 2;
      SortedIsPermutation(s[..middle], lessOrEqual);
      SortedIsPermutation(s[middle..], lessOrEqual);
      MergeIsPermutation(Sorted(s[..middle], lessOrEqual), Sorted(s[middle..], lessOrEqual), lessOrEqual);
      assert s == s[..middle] + s[middle..];
    }
  }

  lemma MergeIsSorted<T(!new)>(a: seq<T>, b: seq<T>, lessOrEqual: (T, T) -> bool)
    requires IsTotalOrder(lessOrEqual)
    requires IsSorted(a, lessOrEqual) && IsSorted(b, lessOrEqual)
    ensures IsSorted(Merge(a, b, lessOrEqual), lessOrEqual)
  {
    if |a| > 0 && |b| > 0 {
      var first, rest;
      if lessOrEqual(a[0], b[0]) {
        MergeIsSorted(a[1..], b, lessOrEqual);
        first, rest := a[0], Merge(a[1..], b, lessOrEqual);
        MergeIsPermutation(a[1..], b, lessOrEqual);
        forall x <- rest ensures lessOrEqual(first, x) {
          assert x in multiset(rest);
          assert x in a[1..] || x in b;
        }
      } else {
        MergeIsSorted(a, b[1..], lessOrEqual);
        first, rest := b[0], Merge(a, b[1..], lessOrEqual);
        MergeIsPermutation(a, b[1..], lessOrEqual);
        forall x <- rest ensures lessOrEqual(first, x) {
          assert x in multiset(rest);
          assert x in a || x in b[1..];
        }
      }
      assert Merge(a, b, lessOrEqual) == [first] + rest;
    }
  }

  lemma SortedIsSorted<T(!new)>(s: seq<T>, lessOrEqual: (T, T) -> bool)
    requires IsTotalOrder(lessOrEqual)
    ensures IsSorted(Sorted(s, lessOrEqual), lessOrEqual)
  {
    if |s| > 1 {
      var middle := |s| / 2;
      SortedIsSorted(s[..middle], lessOrEqual);
      SortedIsSorted(s[middle..], lessOrEqual);
      MergeIsSorted(Sorted(s[..middle], lessOrEqual), Sorted(s[middle..], lessOrEqual), lessOrEqual);
    }
  }

  // The predicate "is equally large as x".
  function EqualTo<T>(x: T, lessOrEqual: (T, T) -> bool): T -> bool {
    y => lessOrEqual(x, y) && lessOrEqual(y, x)
  }

  lemma WhereOfConcat<T>(a: seq<T>, b: seq<T>, keep: T -> bool)
    ensures Where(a + b, keep) == Where(a, keep) + Where(b, keep)
  {
    if |b| == 0 {
      assert a + b == a;
    } else {
      var init := b[..|b| - 1];
      assert (a + b)[..|a + b| - 1] == a + init;
      WhereOfConcat(a, init, keep);
    }
  }

  lemma WhereNone<T>(s: seq<T>, keep: T -> bool)
    requires forall x <- s :: !keep(x)
    ensures Where(s, keep) == []
  {
    if |s| > 0 {
      assert s[|s| - 1] in s;
      WhereNone(s[..|s| - 1], keep);
    }
  }

  // When `y` is as large as `x`, and smaller than the first element of `a`, nothing in `a` is as large as `x`.
  lemma NoneEqual<T(!new)>(a: seq<T>, y: T, x: T, lessOrEqual: (T, T) -> bool)
    requires IsTotalOrder(lessOrEqual) && IsSorted(a, lessOrEqual)
    requires |a| > 0 && !lessOrEqual(a[0], y) && EqualTo(x, lessOrEqual)(y)
    ensures Where(a, EqualTo(x, lessOrEqual)) == []
  {
    forall i | 0 <= i < |a| ensures !EqualTo(x, lessOrEqual)(a[i]) {
      assert i == 0 || lessOrEqual(a[0], a[i]);
      if lessOrEqual(a[i], x) {
        assert lessOrEqual(a[i], y);
        assert lessOrEqual(a[0], y);
      }
    }
    WhereNone(a, EqualTo(x, lessOrEqual));
  }

  lemma {:isolate_assertions} MergeIsStable<T(!new)>(a: seq<T>, b: seq<T>, x: T, lessOrEqual: (T, T) -> bool)
    requires IsTotalOrder(lessOrEqual)
    requires IsSorted(a, lessOrEqual) && IsSorted(b, lessOrEqual)
    ensures Where(Merge(a, b, lessOrEqual), EqualTo(x, lessOrEqual))
         == Where(a, EqualTo(x, lessOrEqual)) + Where(b, EqualTo(x, lessOrEqual))
  {
    var equal := EqualTo(x, lessOrEqual);
    if |a| > 0 && |b| > 0 {
      if lessOrEqual(a[0], b[0]) {
        var rest := Merge(a[1..], b, lessOrEqual);
        MergeIsStable(a[1..], b, x, lessOrEqual);
        WhereOfConcat([a[0]], rest, equal);
        WhereOfConcat([a[0]], a[1..], equal);
        assert a == [a[0]] + a[1..];
      } else {
        var rest := Merge(a, b[1..], lessOrEqual);
        MergeIsStable(a, b[1..], x, lessOrEqual);
        WhereOfConcat([b[0]], rest, equal);
        WhereOfConcat([b[0]], b[1..], equal);
        assert b == [b[0]] + b[1..];
        if equal(b[0]) {   // then everything in `a` is larger
          NoneEqual(a, b[0], x, lessOrEqual);
          assert Where(a, equal) == [];
        } else {
          assert Where([b[0]], equal) == [];
        }
      }
    }
  }

  // Equally large elements keep their order.
  lemma SortedIsStable<T(!new)>(s: seq<T>, x: T, lessOrEqual: (T, T) -> bool)
    requires IsTotalOrder(lessOrEqual)
    ensures Where(Sorted(s, lessOrEqual), EqualTo(x, lessOrEqual)) == Where(s, EqualTo(x, lessOrEqual))
  {
    if |s| > 1 {
      var middle := |s| / 2;
      SortedIsStable(s[..middle], x, lessOrEqual);
      SortedIsStable(s[middle..], x, lessOrEqual);
      SortedIsSorted(s[..middle], lessOrEqual);
      SortedIsSorted(s[middle..], lessOrEqual);
      MergeIsStable(Sorted(s[..middle], lessOrEqual), Sorted(s[middle..], lessOrEqual), x, lessOrEqual);
      WhereOfConcat(s[..middle], s[middle..], EqualTo(x, lessOrEqual));
      assert s == s[..middle] + s[middle..];
    }
  }

  // ---------------------------------------------------------------- lemmas: searching and groups

  // In a sorted sequence, LowerBound separates the smaller elements from the others.
  lemma LowerBoundIsCorrect<T(!new)>(s: seq<T>, x: T, lessOrEqual: (T, T) -> bool)
    requires IsTotalOrder(lessOrEqual) && IsSorted(s, lessOrEqual)
    ensures var i := LowerBound(s, x, lessOrEqual);
            && (forall j | 0 <= j < i :: !lessOrEqual(x, s[j]))
            && (forall j | i <= j < |s| :: lessOrEqual(x, s[j]))
  {
    var before := y => !lessOrEqual(x, y);
    forall i, j | 0 <= i < j < |s| && before(s[j])
      ensures before(s[i])
    {}
  }

  // Find gives the first equal element, and None only when there is none.
  lemma FindIsCorrect<T(!new)>(s: seq<T>, x: T, lessOrEqual: (T, T) -> bool)
    requires IsTotalOrder(lessOrEqual) && IsSorted(s, lessOrEqual)
    ensures var r := Find(s, x, lessOrEqual);
            && (r.Some? ==> forall j | 0 <= j < r.value :: !EqualTo(x, lessOrEqual)(s[j]))
            && (r.None? ==> forall y <- s :: !EqualTo(x, lessOrEqual)(y))
  {
    LowerBoundIsCorrect(s, x, lessOrEqual);
  }

  // A group has exactly the elements with its key, in their order.
  lemma GroupsAreCorrect<T, K>(s: seq<T>, key: T -> K, k: K)
    requires k in Groups(s, key)
    ensures Groups(s, key)[k] == Where(s, x => key(x) == k)
  {
    var init, last := s[..|s| - 1], s[|s| - 1];
    var hasKey := x => key(x) == k;
    if k in Groups(init, key) {
      GroupsAreCorrect(init, key, k);
      assert Where(init, x => key(x) == k) == Where(init, hasKey);
    } else {
      WhereNone(init, hasKey);
    }
  }
}
