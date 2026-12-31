# Plus.Base64

Bytes as text with 64 characters, and back. Pure Dafny.

```dafny
Base64.OfBytes([104, 105])          // "aGk="
Base64.ToBytes("aGk=")              // Success([104, 105])
Base64.ForUrl([104, 105])           // "aGk", with - and _ in place of + and /: for addresses, tokens, names of files
Base64.FromUrl("aGk")               // Success([104, 105])
```

Reading is strict: no spaces, no lines, the `=` where they belong, and no bits at the end that mean nothing. So bytes have exactly one text, and nobody can change a token into another one that means the same.

## Proved

| | Statement |
|---|---|
| `ReadWrite` | both forms are read back as the bytes they were made from |
| `ToBytes`, `FromUrl` | what is accepted is the text that writing these bytes gives, and no other |
| `ForUrlIsPlain` | `ForUrl` has only letters, digits, `-` and `_` |

10 MB are written in 62 ms, and read in 81 ms.
