# Plus.Random

Random values. Externs in `RandomExterns.cs`.

```dafny
import Plus.Random

// Unpredictable, from the operating system: for tokens, keys, identifiers.
var key := Random.Bytes(32);
var die := Random.Below(6);              // 0 to 5, all equally likely; any size of bound
var id := Random.Uuid();                 // version 4, "2f1e9c1a-5b0d-4c3e-9a77-0d5e8c6b1f42"

// Reproducible, from a seed: for tests, sampling, shuffling. Never for secrets.
var g := Random.Seeded(42);
var (n, g1) := g.Next();                 // 64 bits, and the generator to use next
var (d, g2) := g1.Below(6);
var cards, g3 := Random.Shuffle(deck, g2);
```

- A `Generator` is a value (SplitMix64). Use the one that each call returns, or you get the same numbers again.
  `Unseeded()` gives one with a random seed.
- `Shuffle` is proved to return the same elements (`multiset(r) == multiset(xs)`). That all orders are equally
  likely is not proved.
- `Generator.Below` favours no value by more than one part in 2^32; the `Below` that asks the system favours none.
- If the operating system cannot provide random bytes, the program ends with a message. There is no weaker
  fallback. Lengths and bounds are checked when the program runs, so nothing here is trusted by the verifier.
- On Linux .NET takes random bytes from OpenSSL, which has to be installed (`libssl`).
