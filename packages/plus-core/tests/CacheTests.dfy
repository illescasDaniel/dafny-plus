module PlusCacheTests {
  import Plus.Cache
  import opened Std.Wrappers

  method {:test} KeepsWhatWasUsed() {
    var cache: Cache.Cache<string, int> := Cache.Empty(4);
    cache := cache.Put("a", 1, 100).Put("b", 2, 100);
    expect cache.Get("a", 99).0 == Some(1) && cache.Get("a", 100).0 == None && cache.Get("c", 0).0 == None;
    // Half of the room is full; reading "a" puts it with the new ones, and "b" goes.
    cache := cache.Put("c", 3, 100).Get("a", 0).1.Put("d", 4, 100);
    expect cache.Get("a", 0).0 == Some(1) && cache.Get("b", 0).0 == None && cache.Get("c", 0).0 == Some(3) && cache.Get("d", 0).0 == Some(4);
    expect cache.Without("a").Get("a", 0).0 == None && cache.Put("a", 5, 9).Get("a", 0).0 == Some(5);
    // What is too old is not kept.
    expect cache.Get("a", 100).1.Find("a") == None;
  }

  method {:test} NeverHoldsMore() {
    var cache: Cache.Cache<int, int> := Cache.Empty(100);
    for i := 0 to 10_000 {
      cache := cache.Put(i, i * i, 1);
      expect |cache.young| + |cache.before| <= 100;
      expect cache.Get(i, 0).0 == Some(i * i);
      if i >= 50 { expect cache.Find(i - 49).Some?; }
    }
  }
}
