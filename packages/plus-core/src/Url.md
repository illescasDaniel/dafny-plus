# Plus.Url

Whole URLs, percent-encoding, query strings and path segments (RFC 3986; `[` and `]` are also taken after the host, as browsers do). Pure Dafny, no externs.

```dafny
import Plus.Url

Url.PercentEncode("a b/ñ")              // "a%20b%2F%C3%B1"
Url.PercentDecode("a%20b")              // Success("a b")
Url.PercentDecode("100%")               // Failure(InvalidEscape)
Url.PathSegments("/users//a%20b/")      // Success(["users", "a b"])
Url.FormatPath(["users", "a/b"])        // "/users/a%2Fb": no text in a segment can add another one
Url.ParseQuery("q=a+b&lang=es&flag")    // Success([("q", "a b"), ("lang", "es"), ("flag", "")])
Url.Parameter(parameters, "q")          // Some("a b"): the first parameter with that name
Url.FormatQuery([("q", "a b")])         // "q=a%20b"

Url.ParseUrl("https://ana@example.com:8443/a?x=1#top")
// Success(Url("https", Some("ana"), "example.com", Some(8443), "/a", Some("x=1"), Some("top")))
Url.FormatUrl(url)

Url.Resolve(page, "../b?x=2")           // where a link of that page leads: https://ana@example.com:8443/b?x=2
```

- `ParseUrl` reads absolute URLs with a host (`scheme://...`). The parts stay percent-encoded, to be decoded with
  the functions above. Scheme and host are put in lower case. No path is `""`, not `"/"`, and no port is `None`.
  `mailto:` is not read, and `Resolve` reads relative references.
- It checks the characters, that every `%` starts an escape, the scheme, the port, and that the host is not empty.
  It does **not** check that a host is a name that can exist or that `[...]` is a correct IPv6 address (`[:]` passes).
- `Resolve(base, reference)` is for links, redirects and maps of sites (RFC 3986, section 5.2). The result has no `.` or `..` in its path, and is as `Valid()` as `base`. It is as strict as
  `ParseUrl`: pages of others have spaces and letters with accents in their links, so there write `Url.Resolve(page, Url.EscapeForeign(Text.Trim(href)))`, as browsers do. `mailto:`, `javascript:`
  and other URLs without a host are `Failure(InvalidScheme)`, which leaves them out. To see whether two links lead to the same page, compare them with `fragment := None`.
- `PercentEncode` escapes every byte of the UTF-8 form except `A-Z a-z 0-9 - . _ ~`.
- `PercentDecode` is lenient about what was *not* escaped (plain text passes through) and strict
  about what was: a `%` needs two hexadecimal digits, and the decoded bytes must be UTF-8.
- In query strings `+` means a space; `FormatQuery` writes `%20` and never `+`.
- `datatype Error = InvalidEscape | InvalidText`, and from `ParseUrl` `InvalidCharacter(position) | InvalidScheme |
  InvalidHost | InvalidPort`. `Describe(error)` is a text for people.

Proved lemmas:

| Lemma | Statement |
|---|---|
| `DecodeEncodeBytes` | `DecodeBytes(EncodeBytes(bytes)) == Success(bytes)` |
| `PercentDecodeEncode` | `PercentDecode(PercentEncode(s)) == Success(s)` |
| `DecodeQueryComponentOfEncode` | an encoded value also survives decoding as a query component |
| `ParseQueryFormatQuery` | `ParseQuery(FormatQuery(p)) == Success(p)` |
| `PathSegmentsFormatPath` | `PathSegments(FormatPath(s)) == Success(s)` when no segment is empty |
| `ParseUrlFormatUrl` | `ParseUrl(FormatUrl(url)) == Success(url)` for every `url.Valid()` |
| `ResolveFormatUrl` | `Resolve(base, FormatUrl(url)) == Success(url)`: a whole URL leads to itself, when its path has no `.` or `..` |

Also proved: every URL that `ParseUrl` and `Resolve` return is `Valid()`.

Not here: normalization beyond dots (`%2e` is not a dot here, and `:443` stays), international domain names.
