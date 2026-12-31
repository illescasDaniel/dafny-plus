// Plus.Cache: what was asked for lately, up to a number of values and for a time. Pure and verified: it never holds more than `most`, it never
// answers with anything but what was put in last (lemma GetsWhatWasPut), and it forgets a value only when at least half as many others were
// used after it (lemma Stays).
//
// This is the value. For a program with threads there is Plus.Caches in plus-sys, which has the clock as well.
module Plus.Cache {
  import opened Std.Wrappers

  // until: from this time on it is no longer good.
  datatype Kept<V> = Kept(value: V, until: int)

  // Use the type Cache. New values go to `young`. When half of the room is full, that is `before`, and what was there goes, except for what was used again.
  // So nothing has to be written down when a value is read, and none has to be looked for when one must go.
  datatype State<!K(==, !new), V> = State(most: nat, young: map<K, Kept<V>>, before: map<K, Kept<V>>) {
    ghost predicate Valid() { most >= 2 && |young| <= Half() && |before| <= Half() }

    function Half(): nat { most / 2 }

    function Find(key: K): Option<Kept<V>> { if key in young then Some(young[key]) else if key in before then Some(before[key]) else None }

    // The value, when it is there and still good at `now`; and the cache, that knows that it was used.
    function Get(key: K, now: int): (r: (Option<V>, Cache<K, V>))
      requires Valid()
      ensures r.1.most == most
      ensures r.0 == match Find(key) case Some(kept) => (if now < kept.until then Some(kept.value) else None) case None => None
      ensures forall k | r.1.Find(k).Some? :: r.1.Find(k) == Find(k)
    {
      if key in young then
        var kept := young[key];
        if now < kept.until then (Some(kept.value), this) else (None, Without(key))
      else if key in before then
        var kept := before[key];
        if now < kept.until then (Some(kept.value), Used(key, kept)) else (None, Without(key))
      else (None, this)
    }

    // Good until `until`. When there is no room, some of those go that were not used for the longest time.
    function Put(key: K, value: V, until: int): (r: Cache<K, V>)
      requires Valid()
      ensures r.most == most
      ensures r.Find(key) == Some(Kept(value, until))
      ensures forall k | k != key && r.Find(k).Some? :: r.Find(k) == Find(k)
    { Used(key, Kept(value, until)) }

    function Without(key: K): (r: Cache<K, V>)
      requires Valid()
      ensures r.most == most
      ensures forall k :: r.Find(k) == if k == key then None else Find(k)
    {
      Smaller(young, key);
      Smaller(before, key);
      this.(young := if key in young then young - {key} else young, before := if key in before then before - {key} else before)
    }

    function Used(key: K, kept: Kept<V>): (r: Cache<K, V>)
      requires Valid()
      ensures r.most == most
      ensures r.Find(key) == Some(kept)
      ensures forall k | k != key && r.Find(k).Some? :: r.Find(k) == Find(k)
    {
      Larger(young, key, kept);
      if key in young || |young| < Half() then this.(young := young[key := kept]) else State(most, map[key := kept], young)
    }

    // How many others can be used before this one goes.
    ghost function Left(key: K): int {
      if key in young then most / 2 * 2 - |young| else if key in before then most / 2 - |young| else 0
    }
  }

  lemma Smaller<K, V>(m: map<K, V>, key: K)
    ensures |m - {key}| <= |m|
  {
    assert (m - {key}).Keys == m.Keys - {key};
    assert |(m - {key}).Keys| == |m - {key}| && |m.Keys| == |m|;
    if key in m { assert |m.Keys - {key}| == |m.Keys| - 1; } else { assert m.Keys - {key} == m.Keys; }
  }

  lemma Larger<K, V>(m: map<K, V>, key: K, value: V)
    ensures |m[key := value]| == if key in m then |m| else |m| + 1
  {
    assert m[key := value].Keys == m.Keys + {key};
    assert |m[key := value].Keys| == |m[key := value]| && |m.Keys| == |m|;
    if key in m { assert m.Keys + {key} == m.Keys; }
  }

  type Cache<!K(==, !new), V> = s: State<K, V> | s.Valid() witness *

  function Empty<K(!new), V>(most: nat): (r: Cache<K, V>)
    requires most >= 2
    ensures forall k :: r.Find(k) == None
  { State(most, map[], map[]) }

  // Never more values than that.
  lemma HoldsAtMost<K(!new), V>(cache: Cache<K, V>)
    ensures |cache.young| + |cache.before| <= cache.most
  {}

  // What is put in comes out again, for as long as it is good; after that, nothing comes out.
  lemma GetsWhatWasPut<K(!new), V>(cache: Cache<K, V>, key: K, value: V, until: int, now: int)
    ensures cache.Put(key, value, until).Get(key, now).0 == if now < until then Some(value) else None
  {}

  // What was used just now stays while less than half of `most` others are used, and each of them takes one from that.
  lemma Stays<K(!new), V>(cache: Cache<K, V>, key: K, value: V, until: int, now: int, other: K)
    requires other != key
    ensures cache.Put(key, value, until).Left(key) >= cache.most / 2
    ensures cache.Get(key, now).0.Some? ==> cache.Get(key, now).1.Left(key) >= cache.most / 2
    ensures cache.Left(key) > 0 ==> cache.Put(other, value, until).Left(key) >= cache.Left(key) - 1 && cache.Get(other, now).1.Left(key) >= cache.Left(key) - 1
    ensures cache.Left(key) > 0 ==> cache.Find(key).Some?
  {
    Larger(cache.young, other, Kept(value, until));
    Larger(cache.young, key, Kept(value, until));
    if other in cache.before { Larger(cache.young, other, cache.before[other]); }
    if key in cache.before { Larger(cache.young, key, cache.before[key]); }
    Smaller(cache.young, other);
  }
}
