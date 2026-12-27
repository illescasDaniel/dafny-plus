# Plus.Parse

Text to numbers, with errors that say where parsing stopped. Pure Dafny, no externs.

```dafny
import Plus.Parse

Parse.Nat("42")                // Success(42)          Nat("007") == Success(7)
Parse.Nat("12a4")              // Failure(InvalidCharacter(2))
Parse.Nat("")                  // Failure(Empty)
Parse.Int("-42")               // Success(-42)         no leading '+', no spaces
Parse.NatIn("ff", 16)          // Success(255)         radix 2 to 36, letters in any case; also IntIn
Parse.UInt8("256")             // Failure(OutOfRange)  also UInt16/32/64, Int32, Int64
Parse.IntBetween("7", 1, 6)    // Failure(OutOfRange)
Parse.Bool("true")             // Success(true)        only "true" and "false"
```

`datatype Error = Empty | InvalidCharacter(position: nat) | OutOfRange`, with `position < |s|` guaranteed.
`Nat` and `Int` are unbounded. Long numbers are split in halves, so neither the stack nor the time suffers.

Proved lemmas (writing and reading back: see `Plus.Format`):

| Lemma | Statement |
|---|---|
| `ValueOfConcat` | the value of `a + b` is the value of `a` moved `\|b\|` places, plus the value of `b` |
| `NatInOfDigit`, `NatInAppendDigit` | what one digit, alone or at the end, is worth |
| `ValueOfZeros` | leading zeros are worth nothing |
| `IntOfNat`, `IntInOfNat` | `Int(s)` agrees with `Nat(s)`, and `Int("-" + s)` is its negation |

Not here: floating point, digit separators, a leading `+`.
