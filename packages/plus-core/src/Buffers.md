# Plus.Buffers

A sequence that grows at its end, for loops that would otherwise append to a sequence again and again. Pure Dafny, no externs.

You need it when you write a function that makes a long text or list one element at a time. The function stays as you would explain
it; the buffer is only in the loop that is compiled:

```dafny
module Example {
  import opened Std.BoundedInts
  import opened Plus.Buffers

  function Doubled(s: string): string {
    if |s| == 0 then "" else [s[0], s[0]] + Doubled(s[1..])
  } by method {
    var n := Size(s);
    var out := new Buffer<char>();
    for i: uint32 := 0 to n
      invariant out.Valid() && fresh(out.Own())
      invariant out.all + Doubled(s[i..]) == Doubled(s)
    {
      out.Put(s[i]);
      out.Put(s[i]);
    }
    var done := out.Contents();
    return done;
  }
}
```

| | |
|---|---|
| `new Buffer<T>()` | empty |
| `Put(x)`, `PutAll(xs)` | adds one element, or many: long ones are taken as they are, and not copied |
| `PutPart(xs, from, to)` | the same as `PutAll(xs[from..to])`, without making that part first |
| `Contents()` | everything so far, as a sequence |
| `all` | ghost: the same, for invariants |
| `Size(s)` | the length of `s` as `uint32` |

- **What it gains.** Writing a list of numbers as JSON became 35 times as fast, reading it 11 times, with buffers and `uint32` positions
  ([benchmarks](../../../docs/benchmarks.md)).
- **`Size` ends the program** for a sequence of 2³¹ elements or more. .NET cannot make one.
- Loops need two invariants, always the same: `out.Valid() && fresh(out.Own())`.

Proved: `Contents()` is exactly what was put in, in that order.
