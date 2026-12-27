module PlusCoreTests.SortTests {
  import Plus.Sort
  import opened Std.Wrappers

  method {:test} Sorting() {
    expect Sort.Sorted([3, 1, 2, 3, -1], Sort.Numbers()) == [-1, 1, 2, 3, 3];
    expect Sort.Sorted([3, 1, 2], Sort.Descending(Sort.Numbers())) == [3, 2, 1];
    expect Sort.Sorted(["b", "", "ab", "a"], Sort.Texts()) == ["", "a", "ab", "b"];
    expect Sort.Sorted<int>([], Sort.Numbers()) == [];
  }

  // Equal keys stay in order.
  method {:test} Stable() {
    var people := [("Eva", 30), ("Ana", 25), ("Leo", 30), ("Ivo", 25)];
    var byAge := Sort.OnKey((p: (string, int)) => p.1, Sort.Numbers());
    expect Sort.Sorted(people, byAge) == [("Ana", 25), ("Ivo", 25), ("Eva", 30), ("Leo", 30)];
  }

  method {:test} Searching() {
    var s := [1, 3, 3, 5];
    expect Sort.LowerBound(s, 3, Sort.Numbers()) == 1;
    expect Sort.LowerBound(s, 6, Sort.Numbers()) == 4;
    expect Sort.Find(s, 5, Sort.Numbers()) == Some(3);
    expect Sort.Find(s, 4, Sort.Numbers()) == None;
  }

  method {:test} DistinctAndGroups() {
    expect Sort.Distinct([2, 1, 2, 3, 1]) == [2, 1, 3];
    expect Sort.Where([1, 2, 3, 4], (n: int) => n % 2 == 0) == [2, 4];
    expect Sort.Groups([1, 2, 3, 4], (n: int) => n % 2 == 0) == map[false := [1, 3], true := [2, 4]];
  }

  method {:test} Long() {
    var n := 100_000;
    var mixed := seq(n, i requires 0 <= i => (i * 7919) % n);
    expect Sort.Sorted(mixed, Sort.Numbers()) == seq(n, i => i);
    expect |Sort.Distinct(mixed)| == n;
    expect |Sort.Groups(mixed, (x: int) => x % 10)| == 10;
  }
}
