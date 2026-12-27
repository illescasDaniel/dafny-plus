# Plus.Url

Whole URLs, percent-encoding, query strings and path segments (RFC 3986). Pure Dafny, no externs.

```dafny
import Plus.Url

Url.PercentEncode("a b/ñ")              // "a%20b%2F%C3%B1"
Url.PercentDecode("a%20b")              // Success("a b")
Url.PercentDecode("100%")               // Failure(InvalidEscape)
Url.PathSegments("/users//a%20b/")      // Success(["users", "a b"])
Url.ParseQuery("q=a+b&lang=es&flag")    // Success([("q", "a b"), ("lang", "es"), ("flag", "")])
Url.Parameter(parameters, "q")          // Some("a b"): the first parameter with that name
Url.FormatQuery([("q", "a b")])         // "q=a%20b"

Url.ParseUrl("https://ana@example.com:8443/a?x=1#top")
// Success(Url("https", Some("ana"), "example.com", Some(8443), "/a", Some("x=1"), Some("top")))
Url.FormatUrl(url)
```

- `ParseUrl` reads absolute URLs with a host (`scheme://...`). It splits and checks; the parts stay percent-encoded,
  to be decoded with the functions above. The scheme is put in lower case. No path is `""`, not `"/"`, and no
  port is `None`. IPv6 addresses keep their brackets. Relative references and `mailto:` are not read.
- `PercentEncode` escapes every byte of the UTF-8 form except `A-Z a-z 0-9 - . _ ~`.
- `PercentDecode` is lenient about what was *not* escaped (plain text passes through) and strict
  about what was: a `%` needs two hexadecimal digits, and the decoded bytes must be UTF-8.
- In query strings `+` means a space; `FormatQuery` writes `%20` and never `+`.
- `datatype Error = InvalidEscape | InvalidText`, and from `ParseUrl` `InvalidCharacter(position) | InvalidScheme | InvalidHost | InvalidPort`.

Proved lemmas:

| Lemma | Statement |
|---|---|
| `DecodeEncodeBytes` | `DecodeBytes(EncodeBytes(bytes)) == Success(bytes)` |
| `PercentDecodeEncode` | `PercentDecode(PercentEncode(s)) == Success(s)` |
| `DecodeQueryComponentOfEncode` | an encoded value also survives decoding as a query component |
| `ParseQueryFormatQuery` | `ParseQuery(FormatQuery(p)) == Success(p)` |
| `ParseUrlFormatUrl` | `ParseUrl(FormatUrl(url)) == Success(url)` for every `url.Valid()` |

Not here: resolving relative references, normalization, international domain names. `PercentEncode` and
`PercentDecode` are plain recursion: fine for URLs, not meant for megabytes.
