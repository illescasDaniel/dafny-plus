# Plus.Url

Percent-encoding, query strings and path segments (RFC 3986). Pure Dafny, no externs.

```dafny
import Plus.Url

Url.PercentEncode("a b/ñ")              // "a%20b%2F%C3%B1"
Url.PercentDecode("a%20b")              // Success("a b")
Url.PercentDecode("100%")               // Failure(InvalidEscape)
Url.PathSegments("/users//a%20b/")      // Success(["users", "a b"])
Url.ParseQuery("q=a+b&lang=es&flag")    // Success([("q", "a b"), ("lang", "es"), ("flag", "")])
Url.Parameter(parameters, "q")          // Some("a b"): the first parameter with that name
Url.FormatQuery([("q", "a b")])         // "q=a%20b"
```

- `PercentEncode` escapes every byte of the UTF-8 form except `A-Z a-z 0-9 - . _ ~`.
- `PercentDecode` is lenient about what was *not* escaped (plain text passes through) and strict
  about what was: a `%` needs two hexadecimal digits, and the decoded bytes must be UTF-8.
- In query strings `+` means a space; `FormatQuery` writes `%20` and never `+`.
- `datatype Error = InvalidEscape | InvalidText`.

Proved lemmas:

| Lemma | Statement |
|---|---|
| `DecodeEncodeBytes` | `DecodeBytes(EncodeBytes(bytes)) == Success(bytes)` |
| `PercentDecodeEncode` | `PercentDecode(PercentEncode(s)) == Success(s)` |
| `DecodeQueryComponentOfEncode` | an encoded value also survives decoding as a query component |

Not here yet (PLAN.md Phase 2): parsing and printing whole URLs (scheme, host, port, fragment), and the
round trip `ParseQuery(FormatQuery(p)) == Success(p)`, which holds in the tests but is not proved.
These functions are plain recursion: fine for URLs, not meant for megabytes.
