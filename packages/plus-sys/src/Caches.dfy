// Plus.Caches: a cache for a program with threads, as every server is. What it keeps and what it forgets is proved in Plus.Cache.
//
//   var prices := Caches.Create<string, nat>(1000, 60_000);      // up to 1000, each for a minute
//   var price := prices.Get("apple");
//   if price.None? { ...; prices.Put("apple", found); }
module Plus.Caches {
  import opened Std.Wrappers
  import C = Cache
  import Clock
  import Shared

  datatype Cache<!K(==, !new), !V(==, !new)> = Cache(cell: Shared.Variable<C.Cache<K, V>>, milliseconds: nat) {
    method Get(key: K) returns (value: Option<V>) {
      var now := Now();
      value := cell.Update((s: C.Cache<K, V>) => var (found, next) := s.Get(key, now); (next, found));
    }

    method Put(key: K, value: V) {
      var now := Now();
      var until := now + milliseconds;
      var _ := cell.Update((s: C.Cache<K, V>) => (s.Put(key, value, until), ()));
    }

    // When what it was made from has changed.
    method Forget(key: K) { var _ := cell.Update((s: C.Cache<K, V>) => (s.Without(key), ())); }

    method Clear() { var _ := cell.Update((s: C.Cache<K, V>) => (C.Empty(s.most), ())); }
  }

  // Not the time of day, which somebody can set.
  method Now() returns (milliseconds: int) { var ticks := Clock.Monotonic(); return ticks.nanoseconds / 1_000_000; }

  // At most so many values, each for so long. It keeps at least the half of them that was used last.
  method Create<K(==, !new), V(==, !new)>(most: nat, milliseconds: nat) returns (cache: Cache<K, V>)
    requires most >= 2
  {
    var cell: Shared.Variable<C.Cache<K, V>> := Shared.NewVariable(C.Empty(most));
    return Cache(cell, milliseconds);
  }
}
