# Plus.Format

Numbers to text, and small templates. Pure Dafny, no externs.

```dafny
import Plus.Format

Format.Nat(42)              // "42"
Format.Int(-42)             // "-42"
Format.NatIn(255, 16)       // "ff"        radix 2 to 36; also IntIn
Format.Fixed(7, 3)          // "007"       exactly 3 digits: Fixed(1234, 3) == "234"
Format.Decimal(1250, 2)     // "12.50"     1250 hundredths
Format.Template("Hi {name}, {n} new {{mails}}", map["name" := "Ana", "n" := "3"])
                            // Success("Hi Ana, 3 new {mails}")
```

Padding is in `Plus.Text`: `Text.PadStart(Format.Nat(7), 3)` is `"  7"`.

`Template` fails with `UnknownName(name)` or `UnmatchedBrace(position)`. It inserts values as they are: do not
build SQL, HTML or shell commands with it.

| Lemma | Statement |
|---|---|
| `ParseNat`, `ParseInt` | `Parse.Nat(Nat(n)) == Success(n)`, `Parse.Int(Int(n)) == Success(n)` |
| `ParseNatIn`, `ParseIntIn` | the same in any radix |
| `ValueOfFixedIn` | `Fixed` keeps the value when the number fits in the width |
| `TemplateWithoutBraces` | text without braces comes out unchanged |

Not here: rounding, thousands separators, dates, floating point.
