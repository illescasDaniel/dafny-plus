# Plus.Cache

What was asked for lately, up to a number of values and for a time, as an immutable value. For a program with threads and the clock: [Caches](../../plus-sys/src/Caches.md).

```dafny
var cache: Cache.Cache<string, nat> := Cache.Empty(1000);
cache := cache.Put("apple", 3, until := now + 60_000);
var (price, next) := cache.Get("apple", now);                  // Some(3), and the cache that knows that it was used
cache := next;
```

`now` and `until` are numbers of any kind, as milliseconds or steps.

Values are in two halves. New ones, and those that are read again, go to the young half; when it is full, it takes the place of the other, and what was still there is forgotten. So nothing has to be looked for when one must go, and every step takes the same time.

## Proved

| | Statement |
|---|---|
| `HoldsAtMost` | never more than `most` values |
| `GetsWhatWasPut` | what was put in comes out, while it is good, and nothing after that |
| `Stays` | what was used stays until at least half of `most` others were used after it |
