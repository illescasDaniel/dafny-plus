# Plus.Caches

What took long to find out, kept for a while. For programs with threads, as every server is. What it keeps and forgets is proved in [Plus.Cache](../../plus-core/src/Cache.md).

```dafny
var prices := Caches.Create<string, nat>(1000, 60_000);      // up to 1000, each for a minute

var price := prices.Get("apple");
if price.None? {
  var found :- AskForPrice("apple");
  prices.Put("apple", found);
}

prices.Forget("apple");                                      // when it has changed; Clear() for all
```

When it is full, those go that were not used for the longest time; at least half of `most` stay. `Get` takes about 0.4 µs, and `Put` 1 to 2 µs, however many there are.

Two threads can miss the same value at the same time, and then both ask for it.
