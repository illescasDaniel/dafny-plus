# Plus.Utf8

Explicit conversion between text (`string`) and UTF-8 bytes (`seq<uint8>`). Pure Dafny, no externs.

```dafny
import Plus.Utf8

Utf8.Encode("é€")                 // [0xC3, 0xA9, 0xE2, 0x82, 0xAC]
Utf8.Decode([0xC3, 0xA9])         // Success("é")
Utf8.Length("é€")                 // 5   the length of Encode, without making it
Utf8.Decode([0x41, 0xFF])         // Failure(InvalidSequence(1))   offset of the first bad byte
Utf8.IsText([0xC3, 0xA9])         // true: whether Decode succeeds, without making the text
```

- `Encode` is total: with `--unicode-char` every `char` is a Unicode scalar value.
- `Decode` is strict: it rejects bad lead or continuation bytes, truncated input, overlong forms,
  surrogates and values above U+10FFFF. A byte order mark is kept as U+FEFF.
- `DecodeAll` reads whatever is there: U+FFFD for each byte that is part of no character. For streams and logs of others; it is
  `Decode` for everything that `Decode` can read (lemma `DecodeAllOfText`).
- Errors: `datatype Error = InvalidSequence(offset: nat)`, with `offset < |bytes|` guaranteed.
- `Aligned(bytes, i, text, k)` says that byte `i` is where character `k` of the decoded text begins, with lemmas such as `Peek`
  (an ASCII byte is its character). [JsonBytes](JsonBytes.md) reads JSON from bytes with them, and proves that it reads what the text says.

Proved lemmas:

| Lemma | Statement |
|---|---|
| `DecodeEncode` | `Decode(Encode(s)) == Success(s)` |
| `DecodeAtEncodeChar` | an encoded character is read back whatever bytes surround it |
| `EncodeAscii` | ASCII text encodes to one byte per character with the same value |

Also specified: `|s| <= |Encode(s)| <= 4 * |s|`.

Why this exists: the bundled `Std.Unicode` conversions changed their return type between Dafny 4.10
and 4.11 (PLAN.md 2.3), and they are partial. Not proved yet: `Encode(Decode(b).value) == b`.
