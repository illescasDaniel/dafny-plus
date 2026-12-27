# Plus.Parse

Text to numbers, with errors that say where parsing stopped. Pure Dafny, no externs.

```dafny
import Plus.Parse

Parse.Nat("42")       // Success(42)          Nat("007") == Success(7)
Parse.Nat("12a4")     // Failure(InvalidCharacter(2))
Parse.Nat("")         // Failure(Empty)
Parse.Int("-42")      // Success(-42)         no leading '+', no spaces
Parse.Bool("true")    // Success(true)        only "true" and "false"
```

`datatype Error = Empty | InvalidCharacter(position: nat)`, with `position < |s|` guaranteed.
Numbers are unbounded (`nat`, `int`).

Proved lemmas:

| Lemma | Statement |
|---|---|
| `NatOfDigit` | a single digit parses to its value |
| `NatAppendDigit` | `Nat(s + [d]) == Success(Nat(s).value * 10 + DigitValue(d))` |
| `IntOfNat` | `Int(s)` agrees with `Nat(s)`, and `Int("-" + s)` is its negation |

Not here yet (PLAN.md Phase 2): bounded integers, other radixes, and the round trip with number
formatting (`Plus.Format` does not exist yet; `Std.Strings.OfNat` is used for output meanwhile).
