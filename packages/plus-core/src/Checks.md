# Plus.Checks

An `expect` that says what it found, for tests. Pure Dafny.

```dafny
import opened Plus.Checks

method {:test} Counts() {
  Equal(Words("a b"), 2);      // found  3
}                              // wanted 2
```

`expect x == 2` says *expectation violation* and a line; this prints both values before it. A test ends at the first one that is not so.
